#!/usr/bin/env python3
import json
import os
import sys
import click
from click import ClickException

if __name__ == "__main__":
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)

from utils import (
    no_print_fn,
    current_aws_account,
    run_aws_cli,
)


@click.group()
def tf():
    pass


@tf.command()
@click.option("--name", required=True)
@click.option("--summary-file", type=click.File("r"), required=True)
@click.option("--chatbot-topic-arn", required=True)
@click.option("--engagement-plan-arn", required=True)
def create_response_plan(name, summary_file, chatbot_topic_arn, engagement_plan_arn):
    chat_channel = {"chatbotSns": [chatbot_topic_arn]}

    incident_template = {
        "impact": 5,
        "title": name,
        "summary": f"file://{summary_file}",
        "dedupeString": name,
    }

    engagements = [engagement_plan_arn]

    response_plan_arn = run_aws_cli(
        f"aws ssm-incidents create-response-plan "
        f"    --chat-channel '{json_dumps(chat_channel)}' "
        f"    --display-name '{name}' "
        f"    --incident-template '{json_dumps(incident_template)}' "
        f"    --engagements '{json_dumps(engagements)}' "
        f"    --name '{name}' ",
        json_extract_fn=lambda x: x["arn"],
        print_fn=no_print_fn,
    )

    click.echo(response_plan_arn)


@tf.command()
@click.argument(
    "stdin_input",
    type=click.File("r"),
    default="-",
)
def get_response_plan_arn(stdin_input):
    response_plan_info = json.loads(stdin_input.read())
    response_plan_name = response_plan_info["name"]

    response_plan_arn = run_aws_cli(
        f"aws ssm-incidents list-response-plans "
        f"    --query 'responsePlanSummaries[?name==`{response_plan_name}`] | [0].arn' ",
        print_fn=no_print_fn,
    )

    click.echo(json.dumps({"arn": response_plan_arn}))


def json_dumps(x):
    return json.dumps(x, separators=(",", ":"))


@tf.command()
@click.option("--name", required=True)
@click.option("--summary", required=True)
@click.option("--chatbot-topic-arn", required=True)
@click.option("--engagement-plan-arn", required=True)
def destroy_response_plan(name, summary, chatbot_topic_arn, engagement_plan_arn):
    response_plan_arn = run_aws_cli(
        f"aws ssm-incidents list-response-plans "
        f"    --query 'responsePlanSummaries[?name==`{name}`] | [0].arn' ",
        print_fn=no_print_fn,
    )

    run_aws_cli(f"""aws ssm-incidents delete-response-plan --arn {response_plan_arn}""")


if __name__ == "__main__":
    tf()
