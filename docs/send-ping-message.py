#!/usr/bin/env python3
import json
from os import environ
from datetime import datetime
import requests


API_KEY = environ["API_KEY"]
API_ENDPOINT = environ["API_ENDPOINT"]
TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


if __name__ == "__main__":
    ping_events = [
        {
            # those 2 fields are required
            "event_name": "ping",
            "timestamp": datetime.utcnow().strftime(TIMESTAMP_FORMAT),
            # event specific fields
            "source": "test from python script",
        }
    ]

    response = requests.post(
        f"{API_ENDPOINT}/v1/events",
        json=ping_events,
        headers={"X-API-KEY": API_KEY},
    )

    if response.status_code == 201:
        message = "Successfully sent ping event"
    elif response.status_code == 403:
        message = "Invalid API key"
    elif response.status_code == 422:
        message = "Invalid event format"
    else:
        message = "Unexpected return code"

    print(
        f"{message} (response code {response.status_code})\n{json.dumps(response.json(), indent=4)}"
    )
