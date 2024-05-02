# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from dataclasses import dataclass
from os import getenv

import boto3
from datetime import datetime, timedelta, timezone
from typing import List, Tuple


MAX_LOG_EVENTS = 20
ALARM_TYPE = "unknown_extra_fields_saved"
TS_FORMAT = "%Y-%m-%d %H:%M:%S+00:00"


def script_handler(events, context):
    # account_name = events["account_name"]
    # environment_name = events["environment_name"]
    # latest_alarm_state_change = events["latest_alarm_state_change"]
    #
    # return _get_extra_fields_logs(
    #     account_name, environment_name, latest_alarm_state_change, getenv("AWS_REGION")
    # )

    return _get_extra_fields_logs(
        events["alarm_name"],
        events["account_name"],
        events["environment_name"],
        events["latest_alarm_state_change"],
        getenv("AWS_REGION"),
    )


def _get_extra_fields_logs(alarm_name, account_name, environment_name, latest_alarm_state_change, environment_region) -> dict:

    # aws logs tail /aws/lambda/$ENVIRONMENT_NAME-telemetry --format short --since 3m --follow --filter '{ $.message = "Extra fields" }'
    log_group_name = f"/aws/lambda/{environment_name}-telemetry"
    logs_client = boto3.client("logs")

    # query_string = f'fields @timestamp, @message | filter levelname = "WARNING" | sort @timestamp desc | limit {MAX_LOG_EVENTS}'
    # query_string = f'fields @timestamp, @message | sort @timestamp desc | limit {MAX_LOG_EVENTS}'

    query_string = f"""
    fields @timestamp, @message, @logStream, @log
    | filter levelname = "WARNING"
    | filter message = "Extra fields"
    | sort @timestamp desc
    | limit 1000
    """

    start_time = datetime.strptime(latest_alarm_state_change["start_time"], TS_FORMAT)
    start_time = start_time.replace(tzinfo=timezone.utc)
    end_time = datetime.strptime(latest_alarm_state_change["end_time"], TS_FORMAT)
    end_time = end_time.replace(tzinfo=timezone.utc)

    print(f'Getting logs in {log_group_name} for {account_name} - {environment_name} for alarm "{alarm_name}" from {start_time} to {end_time}')

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    response = _wait_for_query(logs_client, query_id)["results"]

    print(response)

    # print(f"Found {len(results)} log events")
    for event in response["results"]:
        print(event)


    return {"errors": []}


def _wait_for_query(logs_client, query_id):
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            return response
        time.sleep(1)