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
                    "title": f":warning: 422 Errors in {events['account_name']} / {events['environment_name']}",
                    "description": f"""
422 ingest errors in Telemetry API
              
Those errors were extracted from Lambda logs (if `error_logging_mode=ALWAYS` errors are always logged, otherwise errors are logged only when requests are sampled by X-Ray).

{new_line.join(to_md_bullet_point(json.loads(error)) for error in events.get('errors', []))}
""",
                },
            }
        ),
    )


def to_md_bullet_point(error):
    return f" - *{error['event_name']}*: `{error['error']}` (build {error['build_number'] or 'unknown'})"
