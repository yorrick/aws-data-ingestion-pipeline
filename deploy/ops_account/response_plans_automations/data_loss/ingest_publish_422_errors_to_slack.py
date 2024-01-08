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
422 ingest errors in Telemetry API from `{events['logs_start_time']}` to `{events['logs_end_time']}` UTC in log group `{events['log_group_name']}` (metric indicates `{events['total_422_errors']}` errors, `{events['total_error_logs']}` errors were found in logs)
              
Those errors were extracted from Lambda logs (if `error_logging_mode=ALWAYS` errors are always logged, otherwise errors are logged only when requests are sampled by X-Ray).

{new_line.join(to_md_bullet_point(json.loads(error_count)) for error_count in events["error_counts"])}
""",
                },
            }
        ),
    )


def to_md_bullet_point(error_count):
    count = error_count["count"]
    error = json.loads(error_count["error"])
    return f" - {count} occurences of *{error['event_name']}*: `{error['error']}` (build {error['build_number'] or 'unknown'})"
