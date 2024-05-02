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
CLOUDWATCH_ALARM_SUFFIX = "dbt_failed_task"
LOOKBACK_WINDOW_IN_DAYS = 2


@dataclass
class ECSTaskInfo:
    task_arn: str
    started_at: datetime
    stopped_at: datetime


def script_handler(events, context):
    account_name = events["account_name"]
    environment_name = events["environment_name"]
    return _get_dbt_logs(account_name, environment_name, getenv("AWS_REGION"))


def _get_dbt_logs(account_name, environment_name, environment_region) -> dict:
    alarm_name = f"{account_name}-{environment_name}-{CLOUDWATCH_ALARM_SUFFIX}"

    start_time, end_time, last_state_change_to_alarm = get_log_time_window(alarm_name)
    ecs_eventbridge_log_group_name = f"/eventbridge/{environment_name}-dbt_task_state"

    ecs_task_arns = get_failed_ecs_task_arns(
        ecs_eventbridge_log_group_name, last_state_change_to_alarm
    )

    if not ecs_task_arns:
        return {"errors": []}

    ecs_task_arn = ecs_task_arns[0]

    task_info = get_ecs_task_info(
        ecs_eventbridge_log_group_name, ecs_task_arn, last_state_change_to_alarm
    )

    return get_errors_from_cloudwatch(
        f"/ecs/{environment_name}-dbt", task_info
    ).to_dict()


def get_failed_ecs_task_arns(
    log_group_name: str, last_state_change_to_alarm: datetime
) -> List[ECSTaskInfo]:
    logs_client = boto3.client("logs")

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(
            (
                last_state_change_to_alarm - timedelta(days=LOOKBACK_WINDOW_IN_DAYS)
            ).timestamp()
            * 1000
        ),
        endTime=int(last_state_change_to_alarm.timestamp() * 1000),
        queryString='fields @message | filter detail.containers.0.exitCode != 0 AND detail.lastStatus = "STOPPED" | sort @timestamp desc | limit 1',
    )["queryId"]

    response = _wait_for_query(query_id)

    return [
        json.loads(event[0]["value"])["detail"]["containers"][0]["taskArn"]
        for event in response["results"]
    ]


def get_ecs_task_info(
    log_group_name: str, task_arn: str, last_state_change_to_alarm: datetime
) -> ECSTaskInfo:
    logs_client = boto3.client("logs")

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(
            (
                last_state_change_to_alarm - timedelta(days=LOOKBACK_WINDOW_IN_DAYS)
            ).timestamp()
            * 1000
        ),
        endTime=int(last_state_change_to_alarm.timestamp() * 1000),
        queryString=f'fields @timestamp | filter detail.taskArn = "{task_arn}" | filter detail.lastStatus = "PROVISIONING" OR detail.lastStatus = "STOPPED" | sort @timestamp',
    )["queryId"]

    results = _wait_for_query(query_id)["results"]

    started_at = results[0][0]["value"]
    stopped_at = results[1][0]["value"]

    return ECSTaskInfo(
        task_arn,
        datetime.strptime(started_at, "%Y-%m-%d %H:%M:%S.%f").replace(
            tzinfo=timezone.utc
        ),
        datetime.strptime(stopped_at, "%Y-%m-%d %H:%M:%S.%f").replace(
            tzinfo=timezone.utc
        ),
    )


@dataclass
class LogErrors:
    logs_start_time: datetime
    logs_end_time: datetime
    errors: List[Tuple[datetime, str]]
    ecs_task_arn: str = None

    def to_dict(self):
        return {
            "logs_start_time": self.logs_start_time.strftime("%Y-%m-%d %H:%M:%S"),
            "logs_end_time": self.logs_end_time.strftime("%Y-%m-%d %H:%M:%S"),
            "errors": [
                json.dumps(
                    {
                        "timestamp": timestamp.strftime("%Y-%m-%d %H:%M:%S.%f")[:-3],
                        "message": message,
                    }
                )
                for timestamp, message in self.errors
            ],
            "ecs_task_arn": self.ecs_task_arn,
        }


def get_errors_from_cloudwatch(
    log_group_name: str, ecs_task_info: ECSTaskInfo
) -> LogErrors:
    logs_client = boto3.client("logs")
    task_id = ecs_task_info.task_arn.split("/")[-1]

    query_string = f'fields @timestamp, @message | filter @logStream = "ecs/python/{task_id}" | filter info.level = "error" | sort @timestamp desc | limit {MAX_LOG_EVENTS}'

    start_time = ecs_task_info.started_at - timedelta(minutes=10)
    end_time = ecs_task_info.stopped_at + timedelta(minutes=10)

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    results = _wait_for_query(query_id)["results"]
    results.reverse()

    errors = []

    for event in results:
        timestamp = event[0]["value"]
        message = json.loads(event[1]["value"])["info"]["msg"]
        errors.append((datetime.strptime(timestamp, "%Y-%m-%d %H:%M:%S.%f"), message))

    return LogErrors(
        start_time,
        end_time,
        errors,
        ecs_task_arn=ecs_task_info.task_arn,
    )


# TODO use alarm context to get the time window for the logs
def get_log_time_window(alarm_name):
    cloudwatch_client = boto3.client("cloudwatch")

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

    # # TODO remove this test
    # last_state_change_to_alarm = datetime.strptime(
    #     "2023-12-11 09:10:48", "%Y-%m-%d %H:%M:%S"
    # ).replace(tzinfo=timezone.utc)

    start_time = last_state_change_to_alarm - timedelta(hours=period_in_hours)
    end_time = last_state_change_to_alarm + timedelta(hours=period_in_hours)

    now = datetime.utcnow().replace(tzinfo=timezone.utc)
    return start_time, min(now, end_time), last_state_change_to_alarm


def _wait_for_query(query_id):
    logs_client = boto3.client("logs")
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] in ("Complete", "Failed", "Cancelled", "Timeout"):
            return response
        time.sleep(1)
