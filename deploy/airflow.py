#!/usr/bin/env python3
import json
import os
from functools import partial
import click
import sys
import base64

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)

from utils import run_aws_cli, no_print_fn, subprocess_run
from sso import SSO_REGION

run_aws_cli = partial(run_aws_cli, print_fn=no_print_fn)
subprocess_run = partial(subprocess_run, print_fn=no_print_fn, capture=True)


@click.group()
def group():
    pass


@group.command()
@click.argument("airflow-environment-name")
@click.argument("dag-name")
def trigger_dag(airflow_environment_name: str, dag_name: str):
    """
    Generate airflow login token for the given environment name
    ./deploy/airflow.py trigger-dag $AIRFLOW_ENVIRONMENT_NAME dbt-installation-test
    """
    token, hostname = run_aws_cli(f"aws mwaa --region {SSO_REGION} create-cli-token --name {airflow_environment_name}",
                                  lambda r: (r["CliToken"], r["WebServerHostname"]))
    result = subprocess_run(f"curl --request POST 'https://{hostname}/aws_mwaa/cli' --header 'Authorization: Bearer {token}' "
                            f"--header 'Content-Type: text/plain' --data-raw 'dags trigger {dag_name}'")

    # all data is placed in json in stdout
    parsed_result = json.loads(result.stdout.decode("utf-8"))
    dag_stdout = parsed_result["stdout"]
    dag_stderr = parsed_result["stderr"]

    click.echo(base64.b64decode(dag_stdout))
    click.echo(base64.b64decode(dag_stderr))


@group.command()
@click.argument("airflow-environment-name")
@click.option(
    "--open-url",
    is_flag=True,
    help="Use this option to generate open command that you can source",
)
def get_airflow_login_url(airflow_environment_name: str, open_url: bool = False):
    """
    ./deploy/airflow.py get-airflow-login-url $AIRFLOW_ENVIRONMENT_NAME --open-url | source
    :param airflow_environment_name:
    :param open_url:
    :return:
    """
    token, hostname = _get_airflow_login_token(airflow_environment_name)
    login_url = f"https://{hostname}/aws_mwaa/aws-console-sso?login=true#{token}"
    if open_url:
        print(f"open '{login_url}'")
    else:
        print(login_url)


def _get_airflow_login_token(airflow_environment_name: str):
    return run_aws_cli(
        f"aws mwaa create-web-login-token --name {airflow_environment_name} --region {SSO_REGION}",
        lambda r: (r["WebToken"], r["WebServerHostname"]),
    )


if __name__ == "__main__":
    group()
