# dependencies should be manually installed in ingest_app_integration_tests.yml before running this script
import json
import re
import subprocess

import click
import requests
from datetime import datetime

from click import ClickException

TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


@click.group()
def group():
    pass


@group.command()
@click.argument("environment-name")
def get_all_environment_aliases(environment_name):
    try:
        raw_ssm_params = subprocess.run(
            "aws ssm get-parameters-by-path --path /environment_alias/ --recursive",
            shell=True,
            capture_output=True,
        ).stdout.decode("utf-8")
        ssm_params = json.loads(raw_ssm_params)["Parameters"]
    except Exception as e:
        raise ClickException(f"Failed to get SSM parameters: {raw_ssm_params}, {e}")

    result = []

    for param in ssm_params:
        if re.match(
            r"/environment_alias/[^/]+/outputs/ENVIRONMENT_NAME", param["Name"]
        ):
            if param["Value"] == environment_name:
                result.append(param["Name"].split("/")[2])

    click.echo(" ".join(result))


@group.command()
@click.argument("api-key")
@click.argument("api-endpoint")
@click.option("--source", default="Ingest app integration tests")
def run_tests(api_key, api_endpoint, source):
    api_endpoint = f"{api_endpoint.rstrip('/')}/v1/events"

    ping_events = [
        {
            # those 2 fields are required
            "event_name": "ping",
            "timestamp": datetime.utcnow().strftime(TIMESTAMP_FORMAT),
            # event specific fields
            "source": source,
        }
    ]

    response = requests.post(
        api_endpoint,
        json=ping_events,
        headers={"X-API-KEY": api_key},
    )

    if not response.status_code == 201:
        raise ClickException(
            f"Unexpected response code {response.status_code} from {api_endpoint}"
        )

    if not isinstance(response.json(), list):
        raise ClickException(
            f"Unexpected response type {type(response.json())} from {api_endpoint} (should be a list)"
        )

    if not len(response.json()) == 1:
        raise ClickException(
            f"Unexpected response type {type(response.json())} from {api_endpoint} (should be a list of length 1)"
        )

    if "event_id" not in response.json()[0]:
        raise ClickException(
            f"Unexpected response from {api_endpoint}: {response.json()}"
        )

    if not re.match(
        r"([a-f0-9]{8})-([a-f0-9]{4})-([a-f0-9]{4})-([a-f0-9]{4})-([a-f0-9]{12})",
        response.json()[0]["event_id"],
    ):
        raise ClickException(
            f"Unexpected event_id format in response "
            f"from {api_endpoint}: {response.json()}"
        )

    click.echo(
        f"Successfully sent a ping event to {api_endpoint} with event_id {response.json()[0]['event_id']}"
    )


if __name__ == "__main__":
    group()
