# python 3.8
import json
import boto3


def script_handler(events, context):
    print(events)

    new_line = "\n"

    # publish errors to SNS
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
                    "title": f":warning: DBT errors in {events['account_name']} / {events['environment_name']}",
                    "description": f"""
Errors found in DBT logs (`/ecs/{events['environment_name']}-dbt`) from `{events['logs_start_time']}` to `{events['logs_end_time']}` (ECS task ARN: `{events['ecs_task_arn']}`)
              
{new_line.join(to_md_bullet_point(json.loads(error)) for error in events.get('errors', []))}
""",
                },
            }
        ),
    )


def to_md_bullet_point(error):
    return f" - {error['timestamp']} - `{error['message']}`"
