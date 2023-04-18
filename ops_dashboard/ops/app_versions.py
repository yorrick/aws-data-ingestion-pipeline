import os
from json import JSONDecodeError
from typing import Dict, List, Any
import boto3
from botocore.exceptions import ClientError
import json
from ops.logging_config import *

logger = logging.getLogger("app_versions_cloudwatch_widget")


def get_secret(client, secret_arn: str, fail_on_error: bool = False) -> Dict[str, str]:
    try:
        raw_secret = client.get_secret_value(SecretId=secret_arn)["SecretString"]
    except ClientError as e:
        logger.warning(f"Failed to get secret value for {secret_arn}: {e}")
        if fail_on_error:
            raise e
        else:
            return {}
    else:
        try:
            result = json.loads(raw_secret)
            logger.info(f"Got secret value for {secret_arn}: {result}")
            return result
        except JSONDecodeError as e:
            logger.warning(
                f"Failed to parse secret value {raw_secret} for {secret_arn}: {e}"
            )
            raise e


def get_appconfig_latest_deployed_config(sts_client, appconfig_read_role_arn: str, region: str, environment_name: str) -> Dict[str, Any]:
    try:
        response = sts_client.assume_role(RoleArn=appconfig_read_role_arn, RoleSessionName='app_versions')
    except ClientError as e:
        logger.warning(f"Failed to assume role {appconfig_read_role_arn}: {e}, maybe it doesn't exist in the environment")
        return {}
    else:
        logger.info(f"Assumed role {appconfig_read_role_arn}")

    session = boto3.Session(
        aws_access_key_id=response['Credentials']['AccessKeyId'],
        aws_secret_access_key=response['Credentials']['SecretAccessKey'],
        aws_session_token=response['Credentials']['SessionToken']
    )
    appconfig_client = session.client('appconfigdata', region_name=region)

    app_id = f"{environment_name}-ingest_api"
    env_id = f"{environment_name}-ingest_api_main"
    config_id = f"{environment_name}-ingest_api"

    logger.info(f"Getting latest deployed configuration for app '{app_id}', environment '{env_id}', config '{config_id}', using role '{appconfig_read_role_arn}'")

    token = appconfig_client.start_configuration_session(
        ApplicationIdentifier=app_id,
        EnvironmentIdentifier=env_id,
        ConfigurationProfileIdentifier=config_id,
    )["InitialConfigurationToken"]

    # get_latest_configuration returns the latest deployed configuration
    config = appconfig_client.get_latest_configuration(ConfigurationToken=token)["Configuration"].read()
    result = json.loads(config.decode("utf-8"))

    logger.info(f"Got latest deployed configuration for app '{app_id}', environment '{env_id}', config '{config_id}', using role '{appconfig_read_role_arn}': {result}")

    return result


def build_table(secrets: Dict[str, Dict[str, str]]) -> List[List[str]]:
    secret_names = sorted(
        list(
            {
                secret_name
                for secret in secrets.values()
                for secret_name in secret.keys()
            }
        )
    )

    table = [["environment"]] + [[key] for key in secret_names]

    for (account_name, environment), secret_values in secrets.items():
        table[0].append(f"{account_name} / {environment}")

        for column in table[1:]:
            key = column[0]
            column.append(secret_values.get(key))

    return table


def render_table(table: List[List[str]]) -> str:
    headers = [column[0] for column in table]
    rows = [
        [column[row_index] for column in table] for row_index in range(1, len(table[0]))
    ]

    return f"""
        <table>
            {render_row(headers, header=True)}
            {"".join([render_row(row) for row in rows])}
        </table> 
    """


def render_row(values: List[Any], header=False) -> str:
    opening_tag = "<th>" if header else "<td>"
    closing_tag = "</th>" if header else "</td>"

    rendered_row = [
        f"{opening_tag}{render_value(value)}{closing_tag}" for value in values
    ]

    return f"""<tr>{"".join(rendered_row)}</tr>"""


def render_value(value: str) -> str:
    if isinstance(value, dict):
        rendered = "</br>".join(
            [f"""{k}: {render_value(value[k])}""" for k in sorted(value.keys())]
        )
        return f"<pre>{rendered}</pre>"

    if value is None:
        return "-"

    return value
