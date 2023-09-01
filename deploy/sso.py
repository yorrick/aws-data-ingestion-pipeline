#!/usr/bin/env python3
import os
import time
from functools import partial
from typing import Dict

import click
import sys

import diskcache
from click import ClickException


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from utils import (
    run_aws_cli,
    no_print_fn,
    get_sso_token,
    get_sso_account_list,
    SSO_ADMIN_ROLE_NAME,
    SSO_REGION,
    SSO_SQL_CLIENT_ROLE_NAME,
)

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


@click.group()
def group():
    pass


@group.command()
@click.option("--role-name", default=SSO_SQL_CLIENT_ROLE_NAME)
@click.option("--include-ops-account", is_flag=True, show_default=True, default=False, help="Generates a profile for the ops account")
@click.option("--include-master-account", is_flag=True, show_default=True, default=False, help="Generates a profile for the master account")
@click.option("--include-analytics-account", is_flag=True, show_default=True, default=False, help="Generates a profile for the analytics account")
def get_all_sql_client_profiles(role_name, include_ops_account, include_master_account, include_analytics_account):
    for account_id in cached_get_sso_account_list(
        include_ops_account, include_master_account, include_analytics_account
    ).values():
        click.echo(
            generate_profile_config(
                _get_account_credentials(account_id, role_name),
                # we always use the same profile name <account-id>_SQLClient no matter what the role is, so that
                # SQL clients do not have to update their connection strings when we change the role name
                f"{account_id}_{SSO_SQL_CLIENT_ROLE_NAME}",
            )
        )


@group.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
@click.option("--role-name", default=SSO_ADMIN_ROLE_NAME)
def get_account_credentials(account_name, role_name):
    click.echo(
        generate_credential_exports(
            _get_account_credentials(
                cached_get_sso_account_list()[account_name], role_name
            ),
        )
    )


def _get_account_credentials(account_id, role_name):
    cache = get_cache()
    key = f"account_credentials_{account_id}_{role_name}"

    account_credentials = cache.get(key)
    if account_credentials is None:
        account_credentials = _get_account_credentials_not_cached(account_id, role_name)
        ttl = int(account_credentials["expiration"] / 1000) - int(time.time())
        cache.set(key, account_credentials, expire=ttl)

    return account_credentials


def _get_account_credentials_not_cached(account_id, role_name):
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


def cached_get_sso_account_list(
        include_ops_account=False,
        include_master_account=False,
        include_analytics_account=False
) -> Dict[str, str]:

    cache = get_cache()
    key = f"account_info-{include_ops_account}-{include_master_account}-{include_analytics_account}"

    account_info = cache.get(key)
    if account_info is None:
        account_info = get_sso_account_list(
            include_ops_account=include_ops_account,
            include_master_account=include_master_account,
            include_analytics_account=include_analytics_account
        )
        cache.set(key, account_info, expire=60 * 60)

    return account_info


def get_cache():
    return diskcache.Cache(os.path.join(ROOT_DIR, "./.cache"))


if __name__ == "__main__":
    group()
