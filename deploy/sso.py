#!/usr/bin/env python3
import os
from functools import partial
import click
import sys
from click import ClickException

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)

from utils import (
    run_aws_cli,
    no_print_fn,
    get_sso_token,
    get_account_info,
    SSO_ADMIN_ROLE_NAME,
    SSO_REGION,
    SSO_SQL_CLIENT_ROLE_NAME,
    subprocess_run,
    SSO_PROFILE_NAME,
)

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


@click.group()
def group():
    pass


@group.command()
def get_all_sql_client_profiles():
    for account_id in get_account_info().values():
        click.echo(
            generate_profile_config(
                _get_account_credentials(account_id, SSO_SQL_CLIENT_ROLE_NAME),
                f"{account_id}_{SSO_SQL_CLIENT_ROLE_NAME}",
            )
        )


@group.command()
@click.argument("account_name")
@click.option("--role-name", default=SSO_ADMIN_ROLE_NAME)
def get_account_credentials(account_name, role_name):
    click.echo(
        generate_credential_exports(
            _get_account_credentials(get_account_info()[account_name], role_name),
        )
    )


def _get_account_credentials(account_id, role_name):
    access_token = get_sso_token()

    roles = run_aws_cli(
        f"aws sso list-account-roles --access-token {access_token} --account-id {account_id} --region {SSO_REGION}",
        lambda r: r["roleList"],
    )

    roles_by_name = {role["roleName"]: role for role in roles}

    if role_name not in roles_by_name:
        raise ClickException(
            f"Could not find role {role_name} for account {account_id}"
        )

    account_credentials = run_aws_cli(
        f"aws sso get-role-credentials --account-id {account_id} --role-name {role_name} "
        f"--access-token {access_token} --region {SSO_REGION}",
        lambda r: r["roleCredentials"],
    )

    return account_credentials


def generate_profile_config(account_credentials, profile_name):
    return (
        f"[{profile_name}]\n"
        f"aws_access_key_id={account_credentials['accessKeyId']}\n"
        f"aws_secret_access_key={account_credentials['secretAccessKey']}\n"
        f"aws_session_token={account_credentials['sessionToken']}\n"
    )


def generate_credential_exports(account_credentials):
    return (
        f"export AWS_ACCESS_KEY_ID='{account_credentials['accessKeyId']}'\n"
        f"export AWS_SECRET_ACCESS_KEY='{account_credentials['secretAccessKey']}'\n"
        f"export AWS_SESSION_TOKEN='{account_credentials['sessionToken']}'\n"
    )


if __name__ == "__main__":
    group()
