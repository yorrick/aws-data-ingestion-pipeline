# python 3.8
import json
import boto3


def script_handler(events, context):
    print(events)
    _publish_extra_field_errors_to_slack(
        events["account_name"],
        events["environment_name"],
        events["sns_topic_arn"],
        events["counts_by_model"],
    )


def _publish_extra_field_errors_to_slack(
    account_name, environment_name, sns_topic_arn, counts_by_model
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
                    "title": f":warning: extra field saved in {account_name} / {environment_name}",
                    "description": f"""
                    TODO try to target a Slack user <@U02UME1FLBB> 
Extra fields were saved into the following models:
{new_line.join([to_md_bullet_point(model_name, field_counts) for model_name, field_counts in counts_by_model.items()])}
""",
                },
            }
        ),
    )


def to_md_bullet_point(model_name, field_counts):
    new_line = "\n"
    return f":black_small_square: *{model_name}*\n{new_line.join([f'   :black_small_square: {field_name}: {field_count}' for field_name, field_count in field_counts.items()])}"
