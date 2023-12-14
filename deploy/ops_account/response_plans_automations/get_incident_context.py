# python 3.8
import boto3
import re


def script_handler(events, context):
    incident_arn = events["incident_arn"]
    return _get_incident_context(incident_arn)


def _get_incident_context(incident_arn: str):
    ssm_incidents_client = boto3.client("ssm-incidents")
    incident_record = ssm_incidents_client.get_incident_record(arn=incident_arn)

    # "arn:aws:cloudwatch:us-east-1:787838529362:alarm:dragon-dev-main-telemetry_api_422_rate"
    cloudwatch_alarm_arn = incident_record["incidentRecord"]["incidentRecordSource"][
        "resourceArn"
    ]
    cloudwatch_alarm_name = cloudwatch_alarm_arn.split(":")[-1]

    # get tags from cloudwatch alarm
    cloudwatch_client = boto3.client("cloudwatch")
    tags = {
        tag["Key"]: tag["Value"]
        for tag in cloudwatch_client.list_tags_for_resource(
            ResourceARN=cloudwatch_alarm_arn
        )["Tags"]
    }

    print(tags)

    sns_topic_arn = incident_record["incidentRecord"]["chatChannel"]["chatbotSns"][0]

    return {
        "account_name": f"{tags['product_name']}-{tags['account_type']}",
        "environment_name": tags["environment"],
        "alarm_name": cloudwatch_alarm_name,
        "alarm_type": tags["alarm_type"],
        "sns_topic_arn": sns_topic_arn,
    }
