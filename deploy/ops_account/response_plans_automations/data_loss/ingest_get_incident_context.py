# python 3.8

import boto3
import re


CLOUDWATCH_ALARM_SUFFIX = "telemetry_api_422_rate"


def script_handler(events, context):
    incident_arn = events["incident_arn"]
    ssm_incidents_client = boto3.client("ssm-incidents")
    incident_record = ssm_incidents_client.get_incident_record(arn=incident_arn)

    # "arn:aws:cloudwatch:us-east-1:787838529362:alarm:dragon-dev-main-telemetry_api_422_rate"
    cloudwatch_alarm_arn = incident_record["incidentRecord"]["incidentRecordSource"][
        "resourceArn"
    ]
    cloudwatch_alarm_name = cloudwatch_alarm_arn.split(":")[-1]

    sns_topic_arn = incident_record["incidentRecord"]["chatChannel"]["chatbotSns"][0]

    # extract account name and environment name from cloudwatch alarm name
    match = re.match(rf"^(.+)-(.+)-{CLOUDWATCH_ALARM_SUFFIX}$", cloudwatch_alarm_name)

    if not match:
        raise ValueError(
            "Could not extract account name and environment name from cloudwatch alarm name"
        )

    return {
        "account_name": match.group(1),
        "environment_name": match.group(2),
        "alarm_suffix": CLOUDWATCH_ALARM_SUFFIX,
        "sns_topic_arn": sns_topic_arn,
    }
