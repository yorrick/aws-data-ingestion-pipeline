import json
import os
import sys
from typing import Dict

import click
import re
from functools import partial
import hcl2
from botocore.exceptions import ClientError
from click import Tuple, ClickException
from click.shell_completion import CompletionItem


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from utils import (
    subprocess_run,
    env_add,
    env_drop,
    no_print_fn,
    current_aws_account,
    current_account_alias,
    get_environment_ssm_vars,
    TerraformVariable,
    ApplyInfo,
    get_ssm_parameters,
    terraform_init_command,
    run_aws_cli,
    get_ssm_parameter,
    AWSCliError,
)


@click.group()
def tf():
    pass


WD = "deploy/game_environment"


subprocess_run = partial(subprocess_run, print_fn=click.echo, cwd=WD, capture=False)


class TerraformVarType(Tuple):
    def __init__(self, tf_var_file_path):
        super().__init__(types=(str, str))
        self.tf_var_file_path = tf_var_file_path

    def shell_complete(self, ctx, param, incomplete):
        with open(self.tf_var_file_path) as f:
            tfvars = dict(
                list(var_block.items())[0] for var_block in hcl2.load(f)["variable"]
            )

        if ctx.parent.args[-1] == "--var":
            # fetch variable names
            return [
                CompletionItem(name, help=get_var_info_help(var_info))
                for name, var_info in tfvars.items()
            ]
        else:
            # fetch variable default and current values
            tf_var_name = ctx.parent.args[-1]

            default_value = CompletionItem(
                serialize_value_for_completion(tfvars[tf_var_name].get("default"), tfvars[tf_var_name]),
                help="Default value"
            )

            try:
                tf_variable_value = get_ssm_parameter(
                    f"/environment/{os.environ['ENVIRONMENT_NAME']}/terraform_variables/{tf_var_name}"
                )["Value"]

                return [
                    CompletionItem(
                        serialize_value_for_completion(tf_variable_value, tfvars[tf_var_name]),
                        help="Current value"
                    ),
                    default_value,
                ]
            except AWSCliError as e:
                return [default_value]


def serialize_value_for_completion(value, tf_variable_info):
    if isinstance(value, str):
        if tf_variable_info.get("type", "string").startswith("${list"):
            # TODO this only gets the first value of array for some reason
            return json.dumps(value.split(","), separators=(",", ":"))
        else:
            # print("YOU ARE A STRING", file=sys.stderr)
            return value
    else:
        result = json.dumps(value, separators=(",", ":"))
        return result


def get_var_info_help(var_info):
    type_info = var_info.get("type")
    if type_info is not None:
        type_info = f"({type_info})"
    else:
        type_info = ""

    default_info = var_info.get("default")
    if default_info is not None:
        default_info = f"Default: {default_info}"
    else:
        default_info = ""

    return f"{var_info.get('description') or ''} {type_info} {default_info}"


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option(
    "--var",
    multiple=True,
    type=TerraformVarType(f"{WD}/variables.tf"),
    nargs=2,
    help="Terraform variable value",
)
def apply(environment_name, environment_region, var_file, var, env_variables={}):
    (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    ) = initialize_terraform_workspace(environment_name, env_variables)

    click.echo(
        f"Setup environment resources using :\n"
        f'\tAccount  {account} ({alias or "no alias defined for this account"})\n'
        f"\tRegion   {environment_region}\n"
        f"\tEnvironment {environment_name}"
    )

    update_environment_list_secret(environment_name)

    if environment_name not in workspaces:
        subprocess_run(
            f"terraform workspace new {environment_name}", env=no_workspace_env
        )

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""

    # read variables from SSM parameter store, command line and context, then re-inject them as terraform variables
    ssm_vars = dict(
        var.to_tuple()
        for var in get_environment_ssm_vars(environment_name, environment_region)
    )
    command_line_vars = dict(
        TerraformVariable.from_command_line(v).to_tuple() for v in var
    )

    all_vars = ssm_vars | command_line_vars
    var_option = " ".join(
        f"--var '{var_name}={var_value}'" for var_name, var_value in all_vars.items()
    )

    subprocess_run(
        f"terraform apply --var environment_region={environment_region} "
        f"--var environment_name={environment_name} --var account_type={account_type} "
        f"--var product_name={product_name} {var_file_option} {var_option}",
        env=workspace_env,
    )

    update_tf_ops_secret(ApplyInfo.current(), environment_name, all_vars)


def update_tf_ops_secret(
    apply_info: ApplyInfo, environment_name: str, vars: Dict[str, str]
):
    secret = {
        "Terraform apply": apply_info.to_dict(),
        "Feature flags": {
            "redshift_enabled": vars.get("create_redshift_resources"),
            "airflow_enabled": vars.get("create_airflow_resources"),
        },
    }

    run_aws_cli(
        f"""aws secretsmanager put-secret-value --secret-id "/environment/{environment_name}/TERRAFORM_INFO" """
        f"--secret-string '{json.dumps(secret)}'"
        "",
        print_fn=no_print_fn,
    )


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
def exports(environment_name, environment_region, env_variables):
    params = get_ssm_parameters(
        f"/environment/{environment_name}/outputs", environment_region
    )
    exports_values = [
        f"export {param['Name'].split('/')[-1]}='{param['Value']}'" for param in params
    ]

    if __name__ == "__main__":
        click.echo("\n".join(exports_values))
        return
    else:
        return exports_values


def update_environment_list_secret(environment_name):
    environments = set(
        json.loads(
            run_aws_cli(
                "aws secretsmanager get-secret-value --secret-id /environments",
                lambda x: x["SecretString"],
                print_fn=no_print_fn,
            )
        )
    )

    if environment_name not in environments:
        environments.add(environment_name)
        run_aws_cli(
            f"aws secretsmanager put-secret-value --secret-id /environments "
            f"--secret-string '{json.dumps(sorted(list(environments)))}'",
            print_fn=no_print_fn,
        )


def initialize_terraform_workspace(environment_name, env_variables):
    no_workspace_env = env_add(env_drop(os.environ, "TF_WORKSPACE"), **env_variables)
    workspace_env = env_add(no_workspace_env, TF_WORKSPACE=environment_name)
    alias = current_account_alias()
    account = current_aws_account()

    (
        account_type,
        product_name,
    ) = get_account_type_and_product_name_from_aws_account_alias(alias)

    if (
        not no_workspace_env["TERRAFORM_BACKEND_BUCKET"]
        == f"phxlabs-{product_name}-{account_type}-ops"
    ):
        raise ClickException(
            f"Your current AWS credentials ({account} / {alias}) do not match the account "
            f"({no_workspace_env['TERRAFORM_BACKEND_BUCKET']}) you are trying to update. "
            f"Please update your credentials using AWS SSO, or load other environment's credentials."
        )

    subprocess_run(f"rm -f .terraform/environment", capture=True, print_fn=no_print_fn)
    subprocess_run(
        terraform_init_command(no_workspace_env["TERRAFORM_BACKEND_BUCKET"]),
        env=no_workspace_env,
        capture=True,
        print_fn=no_print_fn,
    )

    workspaces = {
        raw_workspace.replace("*", "").strip()
        for raw_workspace in subprocess_run(
            f"terraform workspace list",
            capture=True,
            print_fn=no_print_fn,
            env=no_workspace_env,
        )
        .stdout.decode("utf-8")
        .split("\n")
        if raw_workspace
    }

    return (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    )


def get_account_type_and_product_name_from_aws_account_alias(alias):
    if match := re.search(
        r"phxlabs\-insights\-(?P<product>.+)\-(?P<account_type>.+)", alias
    ):
        return match.group("account_type"), match.group("product")
    else:
        raise ClickException(f"Unknown AWS account alias pattern {alias}")


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
def destroy(environment_name, environment_region):
    # TODO find out how to deal with lambda service that takes forever to delete ENIs: experience tells it takes between 10 to 45 minutes,
    # as long as the ENIs are not deleted, subnets cannot be deleted
    # see https://github.com/hashicorp/terraform-provider-aws/issues/10329
    # TODO check that s3 bucket is empty: https://docs.aws.amazon.com/AmazonS3/latest/userguide/empty-bucket.html
    # TODO check that glue database is empty

    workspace_env = env_add(os.environ, TF_WORKSPACE=environment_name)
    no_workspace_env = env_drop(workspace_env, "TF_WORKSPACE")

    subprocess_run(
        f"terraform destroy -var environment_region={environment_region}",
        env=workspace_env,
    )

    subprocess_run(f"terraform workspace select default", env=no_workspace_env)
    subprocess_run(
        f"terraform workspace delete {environment_name}", env=no_workspace_env
    )
