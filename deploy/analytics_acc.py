import boto3
import os
import sys
import json

import click
from functools import partial


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)

WD = "deploy/analytics_account"
TF_VAR_FILE = f"{WD}/variables.tf"

from click_utils import read_tf_var_file, TerraformVarType
from utils import (
    subprocess_run,
    env_drop,
    no_print_fn,
    current_aws_account,
    current_account_alias,
    get_ssm_parameters,
    terraform_init_command,
    run_aws_cli,
    OPS_S3_ACCESS_POINT_NAME,
    ANALYTICS_ACCOUNT_NAME,
    ShellEnvironmentVariable,
    get_var_option
)


ACCOUNT_NAME = os.environ.get("ACCOUNT_NAME")
REGION = os.environ.get("AWS_REGION", "us-east-1")
ANALYTICS_ACCOUNT_ID = "699244842232"
MASTER_SECRET_ARN = f"arn:aws:secretsmanager:{REGION}:{ANALYTICS_ACCOUNT_ID}:secret:product_accounts"


subprocess_run = partial(
    subprocess_run,
    print_fn=click.echo,
    cwd="deploy/analytics_account",
    capture=False,
    env=env_drop(os.environ, "TF_WORKSPACE"),
)

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


@click.group()
def tf():
    pass


def create_catalog_if_not_exists(athena_client, catalog_name, external_acct_id):

    try:
        response = athena_client.get_data_catalog(
            Name=catalog_name
        )

    except athena_client.exceptions.InvalidRequestException as err:
        if (
            err.response["Error"]["Message"]
            != f"DataCatalog {catalog_name} was not found."
        ):
            raise
        # else pass.

    else:
        print("Catalog already exists")
        return

    print(f"creating catalog {catalog_name}")
    response = athena_client.create_data_catalog(
        Name=catalog_name,
        Type="GLUE",
        Parameters={"catalog-id": external_acct_id}
    )
    print(f"response: {response}")
    print("Catalog created.")


def register_all_external_catalogs(account_list):
    """
    Get a list of all accounts that analytics has access to
    Ensure that analytics athena has that catalog registered
    """
    athena_client = boto3.client("athena", region_name=REGION)

    for each_account, account_id in account_list.items():
        print(f"attempting to register catalog on {each_account}")

        catalog_name = f"{each_account}-catalog"
        create_catalog_if_not_exists(
            athena_client,
            catalog_name,
            account_id
        )


def register_all_external_buckets():
    """
    Get a list of all accounts that analytics has access to
    Ensure that analytics QS has the proper s3 bucket registered
    """
    raise NotImplemented(":(")


def is_allowed_access(secrets_client, account_id, each_account):

    environments_arn = f"arn:aws:secretsmanager:{REGION}:{account_id}:secret:/environments"
    resp = secrets_client.get_secret_value(
        SecretId=environments_arn
    )

    environments = json.loads(resp["SecretString"])

    for env_name in environments:

        secret_id = f"arn:aws:secretsmanager:{REGION}:{account_id}:secret:/environment/{env_name}/ANALYTICS_INFO"

        try:
            # this will throw an error if the secret doesn't exist
            # either because we're checking the wrong env or we don't have access:
            resp = secrets_client.get_secret_value(
                SecretId=secret_id
            )
            allowed = json.loads(resp["SecretString"])

            # check all of them.
            # Allowing on one env allows for all, since glue is account-wide.
            if allowed:
                return allowed

        # analytics might not have the cross-account access it needs
        # to check if it has cross-account access:
        except secrets_client.exceptions.ClientError as err:
            continue

    return False


def accounts_accessible_by_analytics(secrets_client, account_list):

    """
    Check which accounts in our list are accessible by the analytics account.
    Secrets we can't access are assumed as false.
    """

    allowed_accounts = {}

    for each_account in account_list:
        if is_allowed_access(secrets_client, each_account["account_id"], each_account["name"]):
            allowed_accounts[each_account["name"]] = each_account["account_id"]

    return allowed_accounts


def get_accounts_from_secret(secrets_client):
    resp = secrets_client.get_secret_value(
        SecretId=MASTER_SECRET_ARN
    )
    environments = json.loads(resp["SecretString"])

    return environments


@tf.command()
def sync_analytics_sources():

    # don't run this in anything but the analytics account:
    if ACCOUNT_NAME != "analytics":
        raise EnvironmentError(
            "the script you are attempting to run should only get executed in the `analytics` account"
        )

    secrets_client = boto3.client("secretsmanager", region_name=REGION)

    # get a list of all accounts:
    account_list = get_accounts_from_secret(secrets_client)
    print(f"checking on accounts: {account_list}")

    # filter that list down to the accounts we can actually access:
    analytics_accessible_accounts = accounts_accessible_by_analytics(secrets_client, account_list)
    print(f"accessible accounts:{analytics_accessible_accounts}")

    # register athena catalogs for those accounts if we haven't already:
    register_all_external_catalogs(analytics_accessible_accounts)

    # register all of our external s3 buckets with quicksight.
    # This looks to be unavailable in the cli/sdk currently :(
    # register_all_external_buckets()


@tf.command()
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option(
    "--var",
    multiple=True,
    type=TerraformVarType(TF_VAR_FILE, lambda: "/account"),
    nargs=2,
    help="Terraform variable value",
)
def apply(terraform_backend_region, var, var_file):

    bucket = f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"

    click.echo(
        f"Setup account resources:\n"
        f'\tAccount {current_aws_account()} ({alias if (alias := current_account_alias()) else "no alias defined for this account"})\n'
        f"\tRegion  {terraform_backend_region}\n"
        f"\tBucket  {bucket}"
    )

    click.echo(f"\n")
    subprocess_run(terraform_init_command(bucket))
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""

    var_option, _ = get_var_option(
        "/account/terraform_variables",
        terraform_backend_region,
        set(read_tf_var_file(TF_VAR_FILE).keys()),
        var,
    )

    subprocess_run(
        f"terraform apply --var terraform_backend_region={terraform_backend_region} "
        f"--var account_name={ANALYTICS_ACCOUNT_NAME} "
        f"{var_file_option} {var_option}"
    )


@tf.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def destroy(account_name, terraform_backend_region, var_file):
    bucket = f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"

    subprocess_run(terraform_init_command(bucket))
    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""

    subprocess_run(
        f"terraform destroy --var terraform_backend_region={terraform_backend_region} --var account_name={account_name} {var_file_option}"
    )

    click.echo(f"Please manually delete the bucket {bucket} in the AWS console")


def exports(terraform_backend_region):
    params = get_ssm_parameters(f"/account/outputs/", terraform_backend_region)
    return ShellEnvironmentVariable.ssm_parameters_to_shell_export_strings(params)
