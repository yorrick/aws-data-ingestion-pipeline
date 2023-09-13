import json
import os
import sys
from typing import Dict, Iterable

import boto3
import click
from functools import partial
from click import ClickException
from smart_open.s3 import MIN_MIN_PART_SIZE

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
    ApplyInfo,
    get_ssm_parameters,
    terraform_init_command,
    run_aws_cli,
    OPS_S3_ACCESS_POINT_NAME,
    get_account_type_and_product_name_from_aws_account_alias,
    ShellEnvironmentVariable,
    get_var_option,
)


@click.group()
def tf():
    pass


WD = "deploy/game_environment"
TF_VAR_FILE = f"{WD}/variables.tf"


subprocess_run = partial(subprocess_run, print_fn=click.echo, cwd=WD, capture=False)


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
    type=TerraformVarType(
        TF_VAR_FILE, lambda: f"/environment/{os.environ['ENVIRONMENT_NAME']}"
    ),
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
    var_option, all_vars = get_var_option(
        f"/environment/{environment_name}/terraform_variables",
        environment_region,
        set(read_tf_var_file(TF_VAR_FILE).keys()),
        var,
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
            "ecs_enabled": vars.get("create_ecs_resources"),
        },
    }

    run_aws_cli(
        f"""aws secretsmanager put-secret-value --secret-id "/environment/{environment_name}/TERRAFORM_INFO" """
        f"--secret-string '{json.dumps(secret)}'"
        "",
        print_fn=no_print_fn,
    )


def exports(environment_name, environment_region):
    params = get_ssm_parameters(
        f"/environment/{environment_name}/outputs", environment_region
    )
    return ShellEnvironmentVariable.ssm_parameters_to_shell_export_strings(params)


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
        == f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"
        # == f"phxlabs-{product_name}-{account_type}-ops"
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


def is_current_batch_complete(max_file_size_in_kb, current_batch, current_element):
    return (sum([o.size for o in current_batch]) + current_element.size) > max_file_size_in_kb * 1024


@tf.command()
@click.argument("s3_prefix")
def generate_file_lists(s3_prefix, max_file_size_in_kb=10):
    s3_objects = list_s3_objects(os.environ["BUCKET_NAME"], s3_prefix)

    for index, batch in enumerate(generate_batches(s3_objects, partial(is_current_batch_complete, max_file_size_in_kb))):
        click.echo(f"Batch {index} ({sum([f.size for f in batch])} bytes):")
        click.echo("\n".join([f"{f.size} {f.key}" for f in batch]))


def generate_batches(iterable, yield_batch_predicate: callable) -> Iterable[list]:
    current_batch = []

    for element in iterable:
        if yield_batch_predicate(current_batch, element):
            yield current_batch
            current_batch = []
        current_batch.append(element)

    if current_batch:
        yield current_batch


def list_s3_objects(bucket_name, prefix):
    """
    Lists all objects in the given bucket and prefix, sorted (List results are always returned in UTF-8 binary order)
    (https://docs.aws.amazon.com/AmazonS3/latest/userguide/ListingKeysUsingAPIs.html)
    :param bucket_name:
    :param prefix:
    :return:
    """
    s3 = boto3.resource("s3")
    bucket = s3.Bucket(bucket_name)

    for obj in bucket.objects.filter(Prefix=prefix, Delimiter="/", MaxKeys=10):
        yield obj


@tf.command()
@click.argument("s3_prefix")
def compact_data(s3_prefix):
    import smart_open
    from smart_open.s3 import _list_bucket

    s3_prefix = s3_prefix.lstrip("/").rstrip("/")
    compacted_file_name = "compacted.gz"

    output_path = f"s3://{os.environ['BUCKET_NAME']}/{s3_prefix}/{compacted_file_name}"
    lines = 0

    # TODO limit the resulting file size by limiting the number of input files, and make multiple batches
    # TODO generate a manifest file so we can know which files were compacted
    # TODO add a timestamp to the compacted file name
    # TODO main goal is to be able to restart the compaction process if it fails

    with smart_open.open(
        output_path,
        "wb",
        compression=".gz",
        # pass parameters to the s3 transport layer
        transport_params={"min_part_size": MIN_MIN_PART_SIZE * 2},
    ) as compacted_file:
        for index, key in enumerate(_list_bucket(
            os.environ["BUCKET_NAME"],
            prefix=s3_prefix,
            accept_key=lambda k: k.endswith(".gz") and not k.endswith(compacted_file_name),
        )):
            print(f"Compacting {key} ({index})")

            with smart_open.open(f"s3://{os.environ['BUCKET_NAME']}/{key}", mode="rb") as events:
                for event in events:
                    compacted_file.write(event)
                    lines += 1
                    print(f"\r{lines} lines", end="")


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def destroy(environment_name, environment_region, var_file):
    # TODO find out how to deal with lambda service that takes forever to delete ENIs: experience tells it takes between 10 to 45 minutes,
    # as long as the ENIs are not deleted, subnets cannot be deleted
    # see https://github.com/hashicorp/terraform-provider-aws/issues/10329
    # TODO check that s3 bucket is empty: https://docs.aws.amazon.com/AmazonS3/latest/userguide/empty-bucket.html
    # TODO check that glue database is empty

    (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    ) = initialize_terraform_workspace(environment_name, {})

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    var_option = get_var_option(
        f"/environment/{environment_name}/terraform_variables",
        environment_region,
        set(read_tf_var_file(TF_VAR_FILE).keys()),
        [],
    )

    subprocess_run(
        f"terraform destroy --var environment_region={environment_region} "
        f"--var environment_name={environment_name} --var account_type={account_type} "
        f"--var product_name={product_name} {var_file_option} {var_option}",
        env=workspace_env,
    )

    subprocess_run(f"terraform workspace select default", env=no_workspace_env)
    subprocess_run(
        f"terraform workspace delete {environment_name}", env=no_workspace_env
    )
