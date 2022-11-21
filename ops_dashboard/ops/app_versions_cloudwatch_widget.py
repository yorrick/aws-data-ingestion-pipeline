import os
import boto3
import json
from ops.logging_config import *

from ops.app_versions import get_secret, build_table, render_table

logger = logging.getLogger("app_versions_cloudwatch_widget")


REGION = os.environ["REGION"]
MASTER_ACCOUNT_SECRET_ARN = os.environ["MASTER_ACCOUNT_SECRET_ARN"]
PRODUCT_ACCOUNTS_SECRET_ARN = os.environ["PRODUCT_ACCOUNTS_SECRET_ARN"]
PRODUCT_ACCOUNTS_SECRET_NAME = (
    PRODUCT_ACCOUNTS_SECRET_ARN.split(":")[-1].rstrip("-??????").replace("*", "{env}")
)
PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN = os.environ[
    "PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN"
]
PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_NAME = (
    PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN.replace("*", "{account_id}")
)


session = boto3.session.Session()
client = session.client(service_name="secretsmanager")


# TODO we can get timestamp window from event sent by CloudWatch,
# this would allow us to get value changes over the time window
def lambda_handler(event, context):
    logger.debug(event)
    logger.debug(context)

    product_accounts = get_secret(client, MASTER_ACCOUNT_SECRET_ARN, fail_on_error=True)
    logger.info(
        f"Found {len(product_accounts)} product accounts: {json.dumps(product_accounts, indent=4)}"
    )

    environments = [
        (product_account["name"], product_account["account_id"], environment)
        for product_account in product_accounts
        for environment in get_secret(
            client,
            PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_NAME.format(
                account_id=product_account["account_id"]
            ),
            # fail_on_error=True
        )
    ]

    logger.info(
        f"Found {len(environments)} environments: {json.dumps(environments, indent=4)}"
    )

    secret_names = {
        (
            account_name,
            env,
        ): f"""arn:aws:secretsmanager:{REGION}:{account_id}:secret:{PRODUCT_ACCOUNTS_SECRET_NAME.format(env=env)}"""
        for account_name, account_id, env in environments
    }

    secrets = {
        (account_name, env): get_secret(client, secret_name)
        for (account_name, env), secret_name in secret_names.items()
    }

    table = build_table(secrets)
    return render_table(table)
