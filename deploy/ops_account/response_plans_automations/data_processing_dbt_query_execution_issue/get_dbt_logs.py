# python 3.8
# nothing but standard library must be used in this file as we don't package any libs in SSM automations yet

import json
import time
from os import getenv

import boto3
from datetime import datetime, timedelta, timezone
from typing import List, Tuple, Optional


MAX_LOG_EVENTS = 20
CLOUDWATCH_ALARM_SUFFIX = "dbt_failed_task"


def script_handler(events, context):
    account_name = events["account_name"]
    environment_name = events["environment_name"]
    return _get_dbt_logs(account_name, environment_name, getenv("AWS_REGION"))


def _get_dbt_logs(account_name, environment_name, environment_region):
    alarm_name = f"{account_name}-{environment_name}-{CLOUDWATCH_ALARM_SUFFIX}"

    # start_time, end_time = get_log_time_window(alarm_name)
    # Note that this time period could be computed from the last alarm state and alarm period
    start_time = datetime.utcnow() - timedelta(hours=72)
    end_time = datetime.utcnow()

    log_group_name = f"/ecs/{environment_name}-dbt"

    client = boto3.client("logs", region_name=environment_region)

    # aws logs tail /ecs/$ENVIRONMENT_NAME-dbt --since 3d --filter-pattern '{ $.info.level = "error" }'
    events = client.filter_log_events(
        logGroupName=log_group_name,
        startTime=int(start_time.timestamp() * 1000),
        endTime=int(end_time.timestamp() * 1000),
        filterPattern="{ $.info.level = \"error\" }",
        limit=MAX_LOG_EVENTS,
    )["events"]

    errors = [
        json.loads(event["message"])["info"]["msg"]
        for event in events
    ]

    return {
        "errors": errors,
    }


# def get_log_time_window(alarm_name):
#     cloudwatch_client = boto3.client("cloudwatch")
#
#     state_changes_to_alarm = [
#         history_item
#         for history_item in cloudwatch_client.describe_alarm_history(
#             AlarmName=alarm_name,
#             HistoryItemType="StateUpdate",
#             ScanBy="TimestampDescending",
#         )["AlarmHistoryItems"]
#         if history_item["HistorySummary"] == "Alarm updated from OK to ALARM"
#     ]
#
#     if not state_changes_to_alarm:
#         raise ValueError(f"Alarm {alarm_name} has never been in ALARM state")
#
#     last_state_change_to_alarm = state_changes_to_alarm[0]["Timestamp"]
#
#     alarm_description = cloudwatch_client.describe_alarms(AlarmNames=[alarm_name])[
#         "MetricAlarms"
#     ][0]
#
#     period_in_hours = (
#         json.loads(alarm_description["StateReasonData"])["period"] / 60 / 60
#     )
#
#     start_time = last_state_change_to_alarm - timedelta(hours=period_in_hours)
#     end_time = last_state_change_to_alarm + timedelta(hours=period_in_hours)
#
#     now = datetime.utcnow().replace(tzinfo=timezone.utc)
#     return start_time, min(now, end_time)
