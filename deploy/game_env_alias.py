import json
import os
import sys
from typing import Dict

import click
from functools import partial
from click import ClickException


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from click_utils import TerraformVarType, read_tf_var_file
from utils import (
    subprocess_run,
    env_add,
    env_drop,
    no_print_fn,
    current_aws_account,
    current_account_alias,
    get_environment_alias_ssm_vars,
    TerraformVariable,
    ApplyInfo,
    get_ssm_parameters,
    terraform_init_command,
    run_aws_cli,
    OPS_S3_ACCESS_POINT_NAME,
    get_account_type_and_product_name_from_aws_account_alias,
    ShellEnvironmentVariable,
)


@click.group()
def tf():
    pass


WD = "deploy/game_environment_alias"
TF_VAR_FILE = f"{WD}/variables.tf"

subprocess_run = partial(subprocess_run, print_fn=click.echo, cwd=WD, capture=False)


@tf.command()
@click.argument("environment-alias-name", envvar="ENVIRONMENT_ALIAS_NAME")
@click.option(
    "--environment-alias-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option(
    "--var",
    multiple=True,
    type=TerraformVarType(
        TF_VAR_FILE,
        lambda: "/environment_alias/{}".format(os.environ["ENVIRONMENT_ALIAS_NAME"]),
    )
    if "ENVIRONMENT_ALIAS_NAME" in os.environ
    else None,
    nargs=2,
    help="Terraform variable value",
)
def apply(
    environment_alias_name, environment_alias_region, var_file, var, env_variables={}
):
    (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    ) = initialize_terraform_workspace(environment_alias_name, env_variables)

    click.echo(
        f"Setup environment resources using :\n"
        f'\tAccount  {account} ({alias or "no alias defined for this account"})\n'
        f"\tRegion   {environment_alias_region}\n"
        f"\tEnvironment {environment_alias_name}"
    )

    if environment_alias_name not in workspaces:
        subprocess_run(
            f"terraform workspace new {environment_alias_name}", env=no_workspace_env
        )

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    declared_vars = set(read_tf_var_file(TF_VAR_FILE).keys())

    # read variables from SSM parameter store, command line and context, then re-inject them as terraform variables
    ssm_vars = dict(
        var.to_tuple()
        for var in get_environment_alias_ssm_vars(
            environment_alias_name, environment_alias_region
        )
        if var.name in declared_vars
    )
    command_line_vars = dict(
        TerraformVariable.from_command_line(v).to_tuple() for v in var
    )

    all_vars = ssm_vars | command_line_vars
    var_option = " ".join(
        f"--var '{var_name}={var_value}'" for var_name, var_value in all_vars.items()
    )

    subprocess_run(
        f"terraform apply --var environment_alias_region={environment_alias_region} "
        f"--var environment_alias_name={environment_alias_name} "
        f"{var_file_option} {var_option}",
        env=workspace_env,
    )


def exports(environment_alias_name, environment_alias_region):
    params = get_ssm_parameters(
        f"/environment_alias/{environment_alias_name}/outputs", environment_alias_region
    )

    values = {
        ShellEnvironmentVariable.from_ssm_parameter(
            param
        ).name: ShellEnvironmentVariable.from_ssm_parameter(param)
        for param in params
    }

    return [v.to_shell_export_string() for v in values.values()], values


def initialize_terraform_workspace(environment_alias_name, env_variables):
    no_workspace_env = env_add(env_drop(os.environ, "TF_WORKSPACE"), **env_variables)
    workspace_env = env_add(no_workspace_env, TF_WORKSPACE=environment_alias_name)
    alias = current_account_alias()
    account = current_aws_account()

    (
        account_type,
        product_name,
    ) = get_account_type_and_product_name_from_aws_account_alias(alias)

    if (
        not no_workspace_env["TERRAFORM_BACKEND_BUCKET"]
        == f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"
    ):
        raise ClickException(
            f"Your current AWS credentials ({account} / {alias}) do not match the account "
            f"({no_workspace_env['TERRAFORM_BACKEND_BUCKET']}) you are trying to update. "
            f"Please update your credentials using AWS SSO, or load other environment's credentials."
        )

    subprocess_run(f"rm -rf .terraform/environment", capture=True, print_fn=no_print_fn)
    subprocess_run(
        f"rm -rf .terraform/environment_alias", capture=True, print_fn=no_print_fn
    )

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


@tf.command()
@click.argument("environment-alias-name", envvar="ENVIRONMENT_ALIAS_NAME")
@click.option(
    "--environment-alias-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
def destroy(environment_alias_name, environment_alias_region):
    workspace_env = env_add(os.environ, TF_WORKSPACE=environment_alias_name)
    no_workspace_env = env_drop(workspace_env, "TF_WORKSPACE")

    subprocess_run(
        f"terraform destroy --var environment_alias_region={environment_alias_region}",
        env=workspace_env,
    )

    subprocess_run(f"terraform workspace select default", env=no_workspace_env)
    subprocess_run(
        f"terraform workspace delete {environment_alias_name}", env=no_workspace_env
    )
