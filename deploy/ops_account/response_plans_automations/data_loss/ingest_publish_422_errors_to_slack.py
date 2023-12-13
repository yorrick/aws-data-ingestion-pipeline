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
        Message=json.dumps({
          #https://docs.aws.amazon.com/chatbot/latest/adminguide/custom-notifs.html
          "version": "1.0",
          "source": "custom",
          "content": {
              "textType": "client-markdown",
              "title": f":warning: 422 Errors in {events['account_name']} / {events['environment_name']}",
              # f"Found {len(trace_summaries)} http requests/traces with 422 errors (requests are sampled by X-Ray so not all requests/errors are returned)"
              "description":
f"""
Errors found in ingest Telemetry API for 422 errors.
              
Those errors were extracted from {len(events.get('xray_traces', []))} traces and logs (requests are sampled by X-Ray so not all requests/errors are returned).

{new_line.join(to_md_bullet_point(json.loads(error)) for error in events.get('errors', []))}
""",
          }
        }),
    )


def to_md_bullet_point(error):
    return f" - *{error['event_name']}*: `{error['error']}` (build {error['build_number'] or 'unknown'})"
