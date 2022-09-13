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
)

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)

from utils import current_aws_account
from game_account import apply as account_apply
from game_environment import apply as environment_apply


@click.command()
@click.argument("account_name")
@click.argument("environment-name", default="main")
@click.option(
    "--environment-region", default="us-east-1", help="Region where Ingest environment runs"
)
@click.option(
    "--terraform-backend-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.pass_context
def environment_credentials(ctx, account_name, environment_name, environment_region, terraform_backend_region):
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

    # account_number = account_mapping[account_name]
    # current_account = current_aws_account()
    # if not current_account == account_mapping[account_name]:
    #     raise ClickException(
    #         f"Current credentials for account '{current_account}' "
    #         f"({account_mapping_reverse.get(current_account, 'Unknown')}) do not match target "
    #         f"account '{account_number}' ({account_name}), please update your current AWS credentials by"
    #         f"going to AWS SSO ('Command line or programmatic access')")

    account_credentials = get_account_credentials(
        account_mapping[account_name], SSO_ADMIN_ROLE_NAME
    )
    os.environ["AWS_ACCESS_KEY_ID"] = account_credentials["accessKeyId"]
    os.environ["AWS_SECRET_ACCESS_KEY"] = account_credentials["secretAccessKey"]
    os.environ["AWS_SESSION_TOKEN"] = account_credentials["sessionToken"]

    # this message is not an error, but we want it printed and not sourced
    click.echo(
        f"Retrieving environment variables values from Terraform, this can take a few seconds",
        err=True,
    )

    # ctx.forward(account_apply)
    account_exports = ctx.invoke(
        account_apply,
        account_name=account_name,
        terraform_backend_region=terraform_backend_region,
        exports_only=True,
    )

    env_variables = {
        export.lstrip("export ").split("=", maxsplit=1)[0]: export.split(
            "=", maxsplit=1
        )[1]
        for export in account_exports
    }

    environment_exports = ctx.invoke(
        environment_apply,
        environment_name=environment_name,
        environment_region=environment_region,
        exports_only=True,
        env_variables=env_variables,
    )

    click.echo(generate_credential_exports(account_credentials))
    click.echo("\n".join(account_exports))
    click.echo("\n".join(environment_exports))


if __name__ == "__main__":
    environment_credentials()
