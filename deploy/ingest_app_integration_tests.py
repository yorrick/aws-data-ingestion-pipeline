# dependencies should be manually installed in ingest_app_integration_tests.yml before running this script
import re

import click
import requests
from datetime import datetime

from click import ClickException

TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


@click.command()
@click.argument("api-key")
@click.argument("api-endpoint")
@click.option("--source", default="Ingest app integration tests")
def integration_tests(api_key, api_endpoint, source):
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
    integration_tests()
