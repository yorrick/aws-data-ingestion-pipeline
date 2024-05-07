# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from collections import Counter
from dataclasses import dataclass
from os import getenv

import boto3
from datetime import datetime, timedelta, timezone
from typing import List, Tuple, Optional


TS_FORMAT = "%Y-%m-%d %H:%M:%S+00:00"


def script_handler(events, context):
    return _get_422_errors(
        events["alarm_name"],
        events["environment_name"],
        getenv("AWS_REGION"),
        events["latest_alarm_state_change"],
    )


def to_dict(event_name, error, build_number):
    return {
        "event_name": event_name,
        "error": error,
        "build_number": build_number,
    }


@dataclass
class LogError:
    event_name: str
    error: str
    build_number: Optional[str]

    def to_dict(self):
        return {
            "event_name": self.event_name,
            "error": self.error,
            "build_number": self.build_number,
        }

    def to_str(self):
        return json.dumps(self.to_dict(), sort_keys=True, separators=(",", ":"))


@dataclass
class LogErrors:
    logs_start_time: datetime
    logs_end_time: datetime
    errors: List[LogError]
    total_422_errors: int
    log_group_name: str

    def to_dict(self):
        error_counts = Counter()
        for error in self.errors:
            error_counts[error.to_str()] += 1

        return {
            "logs_start_time": self.logs_start_time.strftime("%Y-%m-%d %H:%M:%S"),
            "logs_end_time": self.logs_end_time.strftime("%Y-%m-%d %H:%M:%S"),
            "total_error_logs": len(self.errors),
            "total_422_errors": self.total_422_errors,
            "log_group_name": self.log_group_name,
            "error_counts": [
                json.dumps({"error": error, "count": count})
                for error, count in sorted(
                    error_counts.items(), key=lambda x: x[1], reverse=True
                )
            ],
        }


def _get_422_errors(
    alarm_name,
    environment_name,
    environment_region,
    latest_alarm_state_change,
) -> dict:
    cloudwatch_client = boto3.client("cloudwatch", region_name=environment_region)

    start_time = datetime.strptime(latest_alarm_state_change["start_time"], TS_FORMAT).replace(tzinfo=timezone.utc)
    end_time = datetime.strptime(latest_alarm_state_change["end_time"], TS_FORMAT).replace(tzinfo=timezone.utc)

    error_values = get_422_errors_count(
        alarm_name, start_time, end_time, cloudwatch_client
    )
    error_sum = int(sum(error_values))

    if error_sum == 0:
        return

    log_group_name = f"/aws/lambda/{environment_name}-telemetry"
    logs_client = boto3.client("logs", region_name=environment_region)
    logs = get_logs_from_cloudwatch(
        log_group_name,
        start_time,
        end_time,
        logs_client,
    )

    errors = []

    for log_line in logs:
        event_name, error, build_number = get_error_from_lambda_log_line(log_line)
        if error is not None:
            errors.append(LogError(event_name, error, build_number))

    return LogErrors(start_time, end_time, errors, error_sum, log_group_name).to_dict()


def get_422_errors_count(
    alarm_name: str, start_time: datetime, end_time: datetime, cloudwatch_client
) -> List[int]:
    alarm_description = cloudwatch_client.describe_alarms(
        AlarmNames=[f"{alarm_name}_internal"]
    )["MetricAlarms"][0]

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
        if message.get("message") == "Invalid data" and message.get("data") is not None:
            print("=========================")
            print(message)

            return (
                message["data"]["event_name"],
                message["errors"],
                message["data"].get("build"),
            )
        else:
            return None, None, None


def parse_datetime(str_value: str) -> datetime:
    return datetime.strptime(str_value, "%Y-%m-%dT%H:%M:%S")
