import boto3
import os
import sys
import json

import click

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)

from sso import cached_get_sso_account_list

from utils import (
    get_ssm_parameters
)


@click.group()
def tf():
    pass


def create_catalog_if_not_exists(athena_client, catalog_name, external_acct_id):

    try:
        response = athena_client.get_data_catalog(
            Name=catalog_name
        )

    except athena_client.exceptions.InvalidRequestException as err:
        if err.response['Error']['Message'] != f"DataCatalog {catalog_name} was not found.":
            raise
        # else pass.

    else:
        print('Catalog already exists')
        return

    print(f'creating catalog {catalog_name}')
    response = athena_client.create_data_catalog(
        Name=catalog_name,
        Type='GLUE',
        Parameters={
            'catalog-id': external_acct_id
        }
    )
    print(f"response: {response}")
    print("Catalog created.")


def register_all_external_catalogs(account_list):
    """
    Get a list of all accounts that analytics has access to
    Ensure that analytics athena has that catalog registered
    """
    athena_client = boto3.client('athena', region_name='us-east-1')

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


def accounts_accessible_by_analytics(account_list):

    """
    Check which accounts in our list are accessible by the analytics account.
    Secrets we can't access are assumed as false.
    """

    secrets_client = boto3.client('secretsmanager')

    allowed_accounts = {}

    for each_account, account_id in account_list.items():
        secret_id = f"arn:aws:secretsmanager:us-east-1:{account_id}:secret:/environment/dev/ANALYTICS_INFO"
        # print(f"retrieving info on {each_account} for {secret_id}")

        try:
            resp = secrets_client.get_secret_value(
                SecretId=secret_id
            )

        # analytics might not have the cross-account access it needs
        # to check if it has cross-account access:
        except secrets_client.exceptions.ClientError as err:
            continue

        allowed = json.loads(resp['SecretString'])
        if allowed:
            allowed_accounts[each_account] = account_id

    return allowed_accounts


@tf.command()
def sync_analytics_sources():

    # get a list of all accounts:
    account_list = cached_get_sso_account_list()
    print(f"checking on accounts: {account_list}")

    # filter that list down to the accounts we can actually access:
    analytics_accessible_accounts = accounts_accessible_by_analytics(account_list)
    print(f"accessible accounts:{analytics_accessible_accounts}")

    # register athena catalogs for those accounts if we haven't already:
    register_all_external_catalogs(analytics_accessible_accounts)

    # register all of our external s3 buckets with quicksight.
    # This looks to be unavailable in the cli/sdk currently :(
    # register_all_external_buckets()


def exports(terraform_backend_region):
    params = get_ssm_parameters(f"/account/outputs/", terraform_backend_region)
    exports_values = [
        f"export {param['Name'].split('/')[-1]}={param['Value']}" for param in params
    ]

    return exports_values
