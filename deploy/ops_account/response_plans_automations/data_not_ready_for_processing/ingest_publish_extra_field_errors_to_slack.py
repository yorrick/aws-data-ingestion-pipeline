# python 3.8
import json
import boto3


def script_handler(events, context):
    print(events)
    _publish_extra_field_errors_to_slack(
        events["analysts_slack_group_id"],
        events["account_id"],
        events["region"],
        events["account_name"],
        events["environment_name"],
        events["incident_arn"],
        events["sns_topic_arn"],
        events["counts_by_model"],
        events["log_group_name"],
    )


def _publish_extra_field_errors_to_slack(
    analysts_slack_group_id,
    account_id,
    region,
    account_name,
    environment_name,
    incident_arn,
    sns_topic_arn,
    counts_by_model,
    log_group_name,
):
    new_line = "\n"

    counts_by_model = json.loads(counts_by_model)

    # publish errors to SNS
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
                    "title": f":warning: Extra fields saved in {account_name} / {environment_name} [`{account_id}` | `{region}`]",
                    "description": f"""
Extra fields were saved into the following models:
{new_line.join([to_md_bullet_point(model_name, field_counts) for model_name, field_counts in counts_by_model.items()])}\n
""",
                    "nextSteps": [
                        f"This should probably be taken care of by <@{analysts_slack_group_id}>",
                        f"Please query the data in Athena for more details TODO pre write the query",
                        f"Log group name `{log_group_name}`",
                    ],
                },
                "metadata": {
                    "threadId": incident_arn,
                    "relatedResources": [
                        log_group_name,
                    ],
                    "additionalContext": {
                        "incident_arn": incident_arn,
                        "region": region,
                        "log_group_name": log_group_name,
                    },
                },
            },
        ),
    )


def to_md_bullet_point(model_name, field_counts):
    new_line = "\n"
    fields_info = [
        f"   :black_small_square: {field_name}: {field_stats['count']} (from `{field_stats['min_ingest_timestamp_utc']}` to `{field_stats['max_ingest_timestamp_utc']}`)"
        for field_name, field_stats in field_counts.items()
    ]
    return f":black_small_square: *{model_name}*\n{new_line.join(fields_info)}"
