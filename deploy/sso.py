#!/usr/bin/env python3
import os
import time
from functools import partial
from typing import Dict

import click
import sys

import diskcache
from click import ClickException
from liveops_aws_tools.sso import cached_get_sso_account_list, _get_account_credentials

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from utils import (
    run_aws_cli,
    no_print_fn,
    SSO_SQL_CLIENT_ROLE_NAME,
)


SQL_CLIENT_PROFILE_IGNORE_ACCOUNTS = {
    "it-dev"
}


run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)


@click.group()
def group():
    pass


@group.command()
@click.option("--role-name", default=SSO_SQL_CLIENT_ROLE_NAME)
@click.option(
    "--include-ops-account",
    is_flag=True,
    show_default=True,
    default=False,
    help="Generates a profile for the ops account",
)
@click.option(
    "--include-master-account",
    is_flag=True,
    show_default=True,
    default=False,
    help="Generates a profile for the master account",
)
@click.option(
    "--include-analytics-account",
    is_flag=True,
    show_default=True,
    default=False,
    help="Generates a profile for the analytics account",
)
def get_all_sql_client_profiles(
    role_name, include_ops_account, include_master_account, include_analytics_account
):
    for account_name, account_id in cached_get_sso_account_list(
        include_ops_account, include_master_account, include_analytics_account
    ).items():
        if account_name in SQL_CLIENT_PROFILE_IGNORE_ACCOUNTS:
            continue

        click.echo(
            # we always use the same profile name <account-id>_SQLClient no matter what the role is, so that
            # SQL clients do not have to update their connection strings when we change the role name
            _get_account_credentials(account_id, role_name).to_profile_config(
                f"{account_id}_{SSO_SQL_CLIENT_ROLE_NAME}"
            )
        )


if __name__ == "__main__":
    group()
