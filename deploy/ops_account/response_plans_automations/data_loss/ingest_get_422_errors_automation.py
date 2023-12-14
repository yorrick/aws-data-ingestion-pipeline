# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from os import getenv

import boto3
from datetime import datetime, timedelta, timezone
from typing import List, Tuple, Optional


CLOUDWATCH_ALARM_SUFFIX = "telemetry_api_422_rate_internal"


def script_handler(events, context):
    account_name = events["account_name"]
    environment_name = events["environment_name"]

    errors = list(
        _get_422_errors(
            account_name, environment_name, getenv("AWS_REGION"), None, None
        )
    )

    return {
        "errors": [
            json.dumps(to_dict(event_name, error, build_number))
            for event_name, error, build_number in errors
        ],
    }


def to_dict(event_name, error, build_number):
    return {
        "event_name": event_name,
        "error": error,
        "build_number": build_number,
    }


def _get_422_errors(
    account_name,
    environment_name,
    environment_region,
    start_time,
    end_time,
    echo_function=print,
):
    alarm_name = f"{account_name}-{environment_name}-{CLOUDWATCH_ALARM_SUFFIX}"
    cloudwatch_client = boto3.client("cloudwatch", region_name=environment_region)

    if not start_time or not end_time:
        start_time, end_time = get_last_422_errors_time_window(
            alarm_name, cloudwatch_client
        )
        echo_function(
            f"Using time window from latest alarm state: {start_time} to {end_time} UTC"
        )

    error_values = get_422_errors_count(
        alarm_name, start_time, end_time, cloudwatch_client
    )
    error_sum = int(sum(error_values))

    echo_function(
        f"Found {error_sum} 422 errors between {start_time} and {end_time} UTC"
    )

    if error_sum == 0:
        echo_function("No 422 errors found")
        return

    logs_client = boto3.client("logs", region_name=environment_region)
    logs = get_logs_from_cloudwatch(
        f"/aws/lambda/{environment_name}-telemetry",
        start_time,
        end_time,
        logs_client,
    )

    for log_line in logs:
        event_name, error, build_number = get_error_from_lambda_log_line(log_line)
        if error is not None:
            # echo_function(event_name, error)
            yield event_name, error, build_number


def get_last_422_errors_time_window(
    alarm_name: str, cloudwatch_client
) -> (datetime, datetime):
    # get last ALARM state from Cloudwatch
    state_changes_to_alarm = [
        history_item
        for history_item in cloudwatch_client.describe_alarm_history(
            AlarmName=alarm_name,
            HistoryItemType="StateUpdate",
            ScanBy="TimestampDescending",
        )["AlarmHistoryItems"]
        if history_item["HistorySummary"] == "Alarm updated from OK to ALARM"
    ]

    if not state_changes_to_alarm:
        raise ValueError(f"Alarm {alarm_name} has never been in ALARM state")

    last_state_change_to_alarm = state_changes_to_alarm[0]["Timestamp"]

    alarm_description = cloudwatch_client.describe_alarms(AlarmNames=[alarm_name])[
        "MetricAlarms"
    ][0]
    period_in_hours = (
        json.loads(alarm_description["StateReasonData"])["period"] / 60 / 60
    )

    start_time = last_state_change_to_alarm - timedelta(hours=period_in_hours * 2)
    end_time = last_state_change_to_alarm + timedelta(hours=period_in_hours * 2)

    now = datetime.utcnow().replace(tzinfo=timezone.utc)
    return start_time, min(now, end_time)


def get_422_errors_count(
    alarm_name: str, start_time: datetime, end_time: datetime, cloudwatch_client
) -> List[int]:
    alarm_description = cloudwatch_client.describe_alarms(AlarmNames=[alarm_name])[
        "MetricAlarms"
    ][0]

    response = cloudwatch_client.get_metric_data(
        # merge dicts in python 3.8
        MetricDataQueries=[
            {**metric, **{"ReturnData": True}}
            for metric in alarm_description["Metrics"]
        ],
        # MetricDataQueries=[metric | {"ReturnData": True} for metric in alarm_description["Metrics"]],
        StartTime=start_time,
        EndTime=end_time,
    )

    metrics = {metric["Id"]: metric for metric in response["MetricDataResults"]}
    values = metrics["errors_422_count"]["Values"]
    return values


def get_logs_from_cloudwatch(
    log_group_name: str,
    start_time: datetime,
    end_time: datetime,
    logs_client,
):
    query_string = f'fields @log, @timestamp, @message | filter message = "Invalid data" | sort @timestamp'

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    # wait until query is done
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            break
        time.sleep(1)

    return response["results"]


def get_error_from_lambda_log_line(log_line: dict) -> Tuple[str, str, str]:
    result_fields = {field["field"]: field["value"] for field in log_line}

    try:
        message = json.loads(result_fields["@message"])
    except json.decoder.JSONDecodeError:
        return None, None, None
    else:
        if message.get("message") == "Invalid data":
            return (
                message["data"]["event_name"],
                message["errors"],
                message["data"].get("build"),
            )
        else:
            return None, None, None


def parse_datetime(str_value: str) -> datetime:
    return datetime.strptime(str_value, "%Y-%m-%dT%H:%M:%S")
