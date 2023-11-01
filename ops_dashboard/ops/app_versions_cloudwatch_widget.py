import os
import boto3
import json
from ops.logging_config import *

from ops.app_versions import get_secret, build_table, render_table, get_appconfig_latest_deployed_config

logger = logging.getLogger("app_versions_cloudwatch_widget")


REGION = os.environ["REGION"]
PRODUCT_ACCOUNTS_SECRET_ARN = os.environ["PRODUCT_ACCOUNTS_SECRET_ARN"]


PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_ARN = os.environ[
    "PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_ARN"
]
PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_NAME = (
    PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_ARN.split(":")[-1]
    .rstrip("-??????")
    .replace("*", "{env}")
)

PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_ARN = os.environ[
    "PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_ARN"
]
PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_NAME = (
    PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_ARN.split(":")[-1]
    .rstrip("-??????")
    .replace("*", "{env}")
)

PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_ARN = os.environ[
    "PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_ARN"
]
PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_NAME = (
    PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_ARN.split(":")[-1]
    .rstrip("-??????")
    .replace("*", "{env}")
)


PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN = os.environ[
    "PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN"
]
PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_NAME = (
    PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN.replace("*", "{account_id}")
)


session = boto3.session.Session()
secretsmanager_client = session.client(service_name="secretsmanager")
sts_client = session.client(service_name="sts")


# TODO we can get timestamp window from event sent by CloudWatch,
# this would allow us to get value changes over the time window
def lambda_handler(event, context):
    logger.debug(event)
    logger.debug(context)

    product_accounts = get_secret(secretsmanager_client, PRODUCT_ACCOUNTS_SECRET_ARN, fail_on_error=True)
    logger.info(
        f"Found {len(product_accounts)} product accounts: {json.dumps(product_accounts, indent=4)}"
    )

    environments = [
        (product_account["name"], product_account["account_id"], environment)
        for product_account in product_accounts
        for environment in get_secret(
            secretsmanager_client,
            PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_NAME.format(
                account_id=product_account["account_id"]
            ),
            # fail_on_error=True
        )
    ]

    logger.info(
        f"Found {len(environments)} environments: {json.dumps(environments, indent=4)}"
    )

    secrets = {}
    for account_name, account_id, env in environments:
        logger.info(f"Processing {account_name} ({account_id}) {env}")

        terraform_info_secret_name = f"""arn:aws:secretsmanager:{REGION}:{account_id}:secret:{PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_NAME.format(env=env)}"""
        ingest_app_info_secret_name = f"""arn:aws:secretsmanager:{REGION}:{account_id}:secret:{PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_NAME.format(env=env)}"""
        processing_app_info_secret_name = f"""arn:aws:secretsmanager:{REGION}:{account_id}:secret:{PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_NAME.format(env=env)}"""

        ingest_app_config = get_secret(secretsmanager_client, ingest_app_info_secret_name)

        logger.info(
            f"Found {len(ingest_app_config)} ingest app config: {json.dumps(ingest_app_config, indent=4)}"
        )

        if len(ingest_app_config) > 0:
            ingest_app_config_key = list(ingest_app_config.keys())[0]
            ingest_app_config[ingest_app_config_key]["dynamic_config"] = json.dumps(
                get_appconfig_latest_deployed_config(
                    sts_client,
                    f"arn:aws:iam::{account_id}:role/{env}-app_versions",
                    region=REGION,
                    environment_name=env
                ),
                indent=2
            )

        secrets[account_name, env] = (
            get_secret(secretsmanager_client, terraform_info_secret_name)
            | ingest_app_config
            | get_secret(secretsmanager_client, processing_app_info_secret_name)
        )

    table = build_table(secrets)
    return render_table(table)
