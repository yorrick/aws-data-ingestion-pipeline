#!/usr/bin/env python3
import json
import sys
from os import environ
from datetime import datetime
import requests


API_KEY = environ["API_KEY"]
API_ENDPOINT = environ["RAW_API_ENDPOINT"]
TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


if __name__ == "__main__":
    source = "test from python script" if len(sys.argv) == 1 else sys.argv[1]

    ping_events = [
        {
            "event_name": "ping",
            "timestamp": datetime.utcnow().strftime(TIMESTAMP_FORMAT),
            "source": source,
        }
    ]

    response = requests.post(
        f"{API_ENDPOINT}/v1/events",
        json=ping_events,
        headers={"X-API-KEY": API_KEY},
    )

    if not response.status_code == 201:
        raise Exception(f"Unexpected return code {response.status_code}")
    else:
        print(json.dumps(response.json(), indent=4))
