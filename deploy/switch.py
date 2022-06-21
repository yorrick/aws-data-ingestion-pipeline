#!/usr/bin/env python3
import os
import click
import sys

from click import ClickException

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)

from utils import current_aws_account
from game_account import apply as account_apply
from game_pipeline import apply as pipeline_apply


ACCOUNT_MAPPING = {
    'insights-dev': '185932304500',
    'ember-dev': '663016125506',
    'zephyr-dev': '824451169874',
    'oni-dev': '772608730512',
}

ACCOUNT_MAPPING_REVERSE = {account_number: account_name for account_name, account_number in ACCOUNT_MAPPING.items()}

assert len(ACCOUNT_MAPPING) == len(ACCOUNT_MAPPING_REVERSE)


@click.command()
@click.argument('account_name')
@click.argument('pipeline-name')
@click.option('--pipeline-region', default='us-east-1', help='Region where Ingest pipeline runs')
@click.option('--terraform-backend-region', default='us-east-1',
              help='Region where the Terraform states will be stored')
@click.pass_context
def switch(ctx, account_name, pipeline_name, pipeline_region, terraform_backend_region):
    if account_name not in ACCOUNT_MAPPING:
        raise ClickException(f"Unknown account '{account_name}', please add it to ACCOUNT_MAPPING if "
                             f"account name is correct")

    account_number = ACCOUNT_MAPPING[account_name]
    current_account = current_aws_account()
    if not current_account == ACCOUNT_MAPPING[account_name]:
        raise ClickException(
            f"Current credentials for account '{current_account}' "
            f"({ACCOUNT_MAPPING_REVERSE.get(current_account, 'Unknown')}) do not match target "
            f"account '{account_number}' ({account_name}), please update your current AWS credentials by"
            f"going to AWS SSO ('Command line or programmatic access')")

    # this message is not an error, but we want it printed and not sourced
    click.echo(f"Retrieving environment variables values from Terraform, this can take a few seconds", err=True)

    # ctx.forward(account_apply)
    account_exports = ctx.invoke(account_apply, account_name=account_name,
                                 terraform_backend_region=terraform_backend_region,
                                 exports_only=True)

    env_variables = {export.lstrip("export ").split("=", maxsplit=1)[0]: export.split("=", maxsplit=1)[1]
                     for export in account_exports}

    pipeline_exports = ctx.invoke(pipeline_apply, pipeline_name=pipeline_name, pipeline_region=pipeline_region,
                                  exports_only=True, env_variables=env_variables)

    click.echo("\n".join(account_exports))
    click.echo("\n".join(pipeline_exports))


if __name__ == '__main__':
    switch()
