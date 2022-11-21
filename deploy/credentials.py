#!/usr/bin/env python3
import os
import click
import sys

from click import ClickException

from sso import (
    get_account_info,
    get_account_credentials,
    generate_credential_exports,
    SSO_ADMIN_ROLE_NAME,
    _get_account_credentials,
)

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)


import utils
import master_account as master
import ops_account as ops
import game_account
import game_environment


@click.group()
def tf():
    pass


@tf.command()
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.pass_context
def master_account(ctx, terraform_backend_region):
    account_mapping = get_account_info(remove_ignored_accounts=False)
    account_credentials = _get_account_credentials(
        account_mapping[utils.MASTER_ACCOUNT_NAME], SSO_ADMIN_ROLE_NAME
    )

    os.environ["AWS_ACCESS_KEY_ID"] = account_credentials["accessKeyId"]
    os.environ["AWS_SECRET_ACCESS_KEY"] = account_credentials["secretAccessKey"]
    os.environ["AWS_SESSION_TOKEN"] = account_credentials["sessionToken"]

    account_exports = ctx.invoke(
        master.exports,
        terraform_backend_region=terraform_backend_region,
    )

    click.echo(generate_credential_exports(account_credentials))
    click.echo("\n".join(account_exports))
    # to make sure we don't display an old environment name from a product account, we force the environment variable to n/a
    click.echo("export ENVIRONMENT_NAME=n/a")


@tf.command()
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.pass_context
def ops_account(ctx, terraform_backend_region):
    account_mapping = get_account_info(remove_ignored_accounts=False)
    account_credentials = _get_account_credentials(
        account_mapping[utils.OPS_ACCOUNT_NAME], SSO_ADMIN_ROLE_NAME
    )

    os.environ["AWS_ACCESS_KEY_ID"] = account_credentials["accessKeyId"]
    os.environ["AWS_SECRET_ACCESS_KEY"] = account_credentials["secretAccessKey"]
    os.environ["AWS_SESSION_TOKEN"] = account_credentials["sessionToken"]

    account_exports = ctx.invoke(
        ops.exports,
        terraform_backend_region=terraform_backend_region,
    )

    click.echo(generate_credential_exports(account_credentials))
    click.echo("\n".join(account_exports))
    # to make sure we don't display an old environment name from a product account, we force the environment variable to n/a
    click.echo("export ENVIRONMENT_NAME=n/a")


@tf.command()
@click.argument("account_name", envvar="ACCOUNT_NAME")
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.pass_context
def account(ctx, account_name, terraform_backend_region):
    account_mapping = get_account_info()
    account_mapping_reverse = {
        account_number: account_name
        for account_name, account_number in account_mapping.items()
    }
    assert len(account_mapping) == len(account_mapping_reverse)

    if account_name not in account_mapping:
        raise ClickException(
            f"Unknown account '{account_name}' among {list(account_mapping.keys())}"
        )

    account_credentials = _get_account_credentials(
        account_mapping[account_name], SSO_ADMIN_ROLE_NAME
    )

    os.environ["AWS_ACCESS_KEY_ID"] = account_credentials["accessKeyId"]
    os.environ["AWS_SECRET_ACCESS_KEY"] = account_credentials["secretAccessKey"]
    os.environ["AWS_SESSION_TOKEN"] = account_credentials["sessionToken"]

    account_exports = ctx.invoke(
        game_account.exports,
        terraform_backend_region=terraform_backend_region,
    )

    click.echo(generate_credential_exports(account_credentials))
    click.echo("\n".join(account_exports))
    # to make sure we don't display an old environment name from a product account, we force the environment variable to n/a
    click.echo("export ENVIRONMENT_NAME=n/a")

    return account_credentials, account_exports


@tf.command()
@click.argument("account_name", envvar="ACCOUNT_NAME")
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where Ingest environment runs",
)
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.pass_context
def environment(
    ctx, account_name, environment_name, environment_region, terraform_backend_region
):
    account_credentials, account_exports = ctx.invoke(
        account,
        account_name=account_name,
        terraform_backend_region=terraform_backend_region,
    )

    # this message is not an error, but we want it printed and not sourced
    click.echo(
        f"Retrieving environment variables values from SSM Parameter Store, this can take a few seconds",
        err=True,
    )

    env_variables = {
        export.lstrip("export ").split("=", maxsplit=1)[0]: export.split(
            "=", maxsplit=1
        )[1]
        for export in account_exports
    }

    environment_exports = ctx.invoke(
        game_environment.exports,
        environment_name=environment_name,
        environment_region=environment_region,
        env_variables=env_variables,
    )

    click.echo("\n".join(environment_exports))


if __name__ == "__main__":
    tf()
