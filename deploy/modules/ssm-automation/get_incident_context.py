# python 3.8
import re

import boto3
import json
from datetime import datetime, timedelta, timezone


TS_FORMAT = "%Y-%m-%d %H:%M:%S+00:00"


def get_incident_context(events, context):
    incident_arn = events["incident_arn"]
    return _get_incident_context(incident_arn)


def _get_incident_context(incident_arn: str):
    ssm_incidents_client = boto3.client("ssm-incidents")
    incident_record = ssm_incidents_client.get_incident_record(arn=incident_arn)

    cloudwatch_alarm_arn = incident_record["incidentRecord"]["incidentRecordSource"][
        "resourceArn"
    ]
    cloudwatch_alarm_name = cloudwatch_alarm_arn.split(":")[-1]
    account_id = cloudwatch_alarm_arn.split(":")[4]
    region = cloudwatch_alarm_arn.split(":")[3]

    # get tags from cloudwatch alarm
    cloudwatch_client = boto3.client("cloudwatch")
    tags = {
        tag["Key"]: tag["Value"]
        for tag in cloudwatch_client.list_tags_for_resource(
            ResourceARN=cloudwatch_alarm_arn
        )["Tags"]
    }

    sns_topic_arn = incident_record["incidentRecord"]["chatChannel"]["chatbotSns"][0]
    alarm_state_changes = get_alarm_state_changes(cloudwatch_alarm_name)
    account_name = f"{tags['product_name']}-{tags['account_type']}"
    environment_name = tags["environment"] if "environment" in tags else None
    response_plan_arn = re.sub(r"(.+):(incident-record)/(.+)/(.+)", r"\1:response-plan/\3", incident_record["incidentRecord"]["arn"])
    response_plan_display_name = ssm_incidents_client.get_response_plan(arn=response_plan_arn)["displayName"]

    # publish message to Slack through SNS topic (with Chatbot integration)
    sns_client = boto3.client("sns")
    sns_client.publish(
        TopicArn=sns_topic_arn,
        Message=json.dumps(
            {
                # https://docs.aws.amazon.com/chatbot/latest/adminguide/custom-notifs.html
                "version": "1.0",
                "source": "custom",
                "content": {
                    "textType": "client-markdown",
                    "title": f":warning: {response_plan_display_name} {account_name} / {environment_name} [`{account_id}` | `{region}`]",
                    "description": f"""This response plan was triggered by the alarm `{cloudwatch_alarm_name}`, more details in the thread""",
                },
                "metadata": {
                    "threadId": incident_arn,
                    "additionalContext": {
                        # this context key is used by Slack to display the "close incident" button
                        "incident_arn": incident_arn,
                        "region": region,
                    },
                },
            },
        ),
    )

    return {
        "account_id": account_id,
        "region": region,
        "account_name": account_name,
        "environment_name": environment_name,
        "response_plan_arn": response_plan_arn,
        "response_plan_display_name": response_plan_display_name,
        "alarm_name": cloudwatch_alarm_name,
        "alarm_type": tags["alarm_type"],
        "sns_topic_arn": sns_topic_arn,
        "latest_alarm_state_change": alarm_state_changes[0],
    }


def no_matching_step(events, context):
    # publish message to Slack through SNS topic (with Chatbot integration)
    sns_client = boto3.client("sns")
    sns_client.publish(
        TopicArn=events["sns_topic_arn"],
        Message=json.dumps(
            {
                # https://docs.aws.amazon.com/chatbot/latest/adminguide/custom-notifs.html
                "version": "1.0",
                "source": "custom",
                "content": {
                    "textType": "client-markdown",
                    "title": f"Could not find a matching step for the incident",
                    "description": f"""Alarm {events["alarm_name"]} triggered the incident, but no matching step was found. Please investigate the incident manually.""",
                },
                "metadata": {
                    "threadId": events["incident_arn"],
                },
            },
        ),
    )
    return {"error": "No matching step"}


def get_alarm_state_changes(alarm_name):
    cloudwatch_client = boto3.client("cloudwatch")

    state_changes_to_alarm = [
        history_item
        for history_item in cloudwatch_client.describe_alarm_history(
            AlarmName=alarm_name,
            HistoryItemType="StateUpdate",
            ScanBy="TimestampDescending",
            AlarmTypes=["MetricAlarm", "CompositeAlarm"],
        )["AlarmHistoryItems"]
        if history_item["HistorySummary"] == "Alarm updated from OK to ALARM"
    ]

    if not state_changes_to_alarm:
        return []
        # raise ValueError(f"Alarm {alarm_name} has never been in ALARM state")

    period_in_hours = get_alarm_period_in_seconds(alarm_name) / 60 / 60
    now = datetime.utcnow().replace(tzinfo=timezone.utc)

    result = []

    for state_change in state_changes_to_alarm:
        state_change_to_alarm = state_change["Timestamp"]
        # print(state_change["Timestamp"])
        start_time = state_change_to_alarm - timedelta(hours=period_in_hours)
        end_time = state_change_to_alarm + timedelta(hours=period_in_hours)

        result.append(
            {
                "start_time": start_time.strftime(TS_FORMAT),
                "end_time": min(now, end_time).strftime(TS_FORMAT),
                "last_state_change_to_alarm": state_change_to_alarm.strftime(TS_FORMAT),
            }
        )

    return result


def get_alarm_period_in_seconds(alarm_name: str) -> int:
    cloudwatch_client = boto3.client("cloudwatch")
    alarm_descriptions = cloudwatch_client.describe_alarms(
        AlarmNames=[alarm_name], AlarmTypes=["MetricAlarm", "CompositeAlarm"]
    )

    if alarm_descriptions["MetricAlarms"]:
        alarm_description = alarm_descriptions["MetricAlarms"][0]
        return alarm_description["Period"]
    else:
        children = cloudwatch_client.describe_alarms(
            ChildrenOfAlarmName=alarm_name,
        )
        children_alarm_names = [
            a["AlarmName"]
            for a in (children["CompositeAlarms"] + children["MetricAlarms"])
        ]
        return max(
            get_alarm_period_in_seconds(alarm_name)
            for alarm_name in children_alarm_names
        )
