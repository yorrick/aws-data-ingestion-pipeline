import json
import os
import sys
import time
from typing import Dict, List, Tuple
from datetime import datetime, timedelta

import click
from functools import partial
from click import ClickException


ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, ROOT_DIR)


from click_utils import TerraformVarType, read_tf_var_file
from utils import (
    subprocess_run,
    env_add,
    env_drop,
    no_print_fn,
    current_aws_account,
    current_account_alias,
    ApplyInfo,
    get_ssm_parameters,
    terraform_init_command,
    run_aws_cli,
    OPS_S3_ACCESS_POINT_NAME,
    get_account_type_and_product_name_from_aws_account_alias,
    ShellEnvironmentVariable,
    get_var_option,
)


@click.group()
def tf():
    pass


WD = "deploy/game_environment"
TF_VAR_FILE = f"{WD}/variables.tf"


subprocess_run = partial(subprocess_run, print_fn=click.echo, cwd=WD, capture=False)


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
@click.option(
    "--var",
    multiple=True,
    type=TerraformVarType(
        TF_VAR_FILE, lambda: f"/environment/{os.environ['ENVIRONMENT_NAME']}"
    ),
    nargs=2,
    help="Terraform variable value",
)
def apply(environment_name, environment_region, var_file, var, env_variables={}):
    (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    ) = initialize_terraform_workspace(environment_name, env_variables)

    click.echo(
        f"Setup environment resources using :\n"
        f'\tAccount  {account} ({alias or "no alias defined for this account"})\n'
        f"\tRegion   {environment_region}\n"
        f"\tEnvironment {environment_name}"
    )

    update_environment_list_secret(environment_name)

    if environment_name not in workspaces:
        subprocess_run(
            f"terraform workspace new {environment_name}", env=no_workspace_env
        )

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    var_option, all_vars = get_var_option(
        f"/environment/{environment_name}/terraform_variables",
        environment_region,
        set(read_tf_var_file(TF_VAR_FILE).keys()),
        var,
    )

    subprocess_run(
        f"terraform apply --var environment_region={environment_region} "
        f"--var environment_name={environment_name} --var account_type={account_type} "
        f"--var product_name={product_name} {var_file_option} {var_option}",
        env=workspace_env,
    )

    update_tf_ops_secret(ApplyInfo.current(), environment_name, all_vars)


def update_tf_ops_secret(
    apply_info: ApplyInfo, environment_name: str, vars: Dict[str, str]
):
    secret = {
        "Terraform apply": apply_info.to_dict(),
        "Feature flags": {
            "redshift_enabled": vars.get("create_redshift_resources"),
            "airflow_enabled": vars.get("create_airflow_resources"),
            "ecs_enabled": vars.get("create_ecs_resources"),
        },
    }

    run_aws_cli(
        f"""aws secretsmanager put-secret-value --secret-id "/environment/{environment_name}/TERRAFORM_INFO" """
        f"--secret-string '{json.dumps(secret)}'"
        "",
        print_fn=no_print_fn,
    )


def exports(environment_name, environment_region):
    params = get_ssm_parameters(
        f"/environment/{environment_name}/outputs", environment_region
    )
    return ShellEnvironmentVariable.ssm_parameters_to_shell_export_strings(params)


def update_environment_list_secret(environment_name):
    environments = set(
        json.loads(
            run_aws_cli(
                "aws secretsmanager get-secret-value --secret-id /environments",
                lambda x: x["SecretString"],
                print_fn=no_print_fn,
            )
        )
    )

    if environment_name not in environments:
        environments.add(environment_name)
        run_aws_cli(
            f"aws secretsmanager put-secret-value --secret-id /environments "
            f"--secret-string '{json.dumps(sorted(list(environments)))}'",
            print_fn=no_print_fn,
        )


def initialize_terraform_workspace(environment_name, env_variables):
    no_workspace_env = env_add(env_drop(os.environ, "TF_WORKSPACE"), **env_variables)
    workspace_env = env_add(no_workspace_env, TF_WORKSPACE=environment_name)
    alias = current_account_alias()
    account = current_aws_account()

    (
        account_type,
        product_name,
    ) = get_account_type_and_product_name_from_aws_account_alias(alias)

    if (
        not no_workspace_env["TERRAFORM_BACKEND_BUCKET"]
        == f"arn:aws:s3:us-east-1:{current_aws_account()}:accesspoint/{OPS_S3_ACCESS_POINT_NAME}"
        # == f"phxlabs-{product_name}-{account_type}-ops"
    ):
        raise ClickException(
            f"Your current AWS credentials ({account} / {alias}) do not match the account "
            f"({no_workspace_env['TERRAFORM_BACKEND_BUCKET']}) you are trying to update. "
            f"Please update your credentials using AWS SSO, or load other environment's credentials."
        )

    subprocess_run(f"rm -f .terraform/environment", capture=True, print_fn=no_print_fn)
    subprocess_run(
        terraform_init_command(no_workspace_env["TERRAFORM_BACKEND_BUCKET"]),
        env=no_workspace_env,
        capture=True,
        print_fn=no_print_fn,
    )

    workspaces = {
        raw_workspace.replace("*", "").strip()
        for raw_workspace in subprocess_run(
            f"terraform workspace list",
            capture=True,
            print_fn=no_print_fn,
            env=no_workspace_env,
        )
        .stdout.decode("utf-8")
        .split("\n")
        if raw_workspace
    }

    return (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    )


@tf.command()
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option("--var-file", help="Terraform var file", type=click.Path(exists=True))
def destroy(environment_name, environment_region, var_file):
    # TODO find out how to deal with lambda service that takes forever to delete ENIs: experience tells it takes between 10 to 45 minutes,
    # as long as the ENIs are not deleted, subnets cannot be deleted
    # see https://github.com/hashicorp/terraform-provider-aws/issues/10329
    # TODO check that s3 bucket is empty: https://docs.aws.amazon.com/AmazonS3/latest/userguide/empty-bucket.html
    # TODO check that glue database is empty

    (
        account,
        alias,
        workspaces,
        no_workspace_env,
        workspace_env,
        account_type,
        product_name,
    ) = initialize_terraform_workspace(environment_name, {})

    var_file_option = f"--var-file {os.path.abspath(var_file)}" if var_file else ""
    var_option = get_var_option(
        f"/environment/{environment_name}/terraform_variables",
        environment_region,
        set(read_tf_var_file(TF_VAR_FILE).keys()),
        [],
    )

    subprocess_run(
        f"terraform destroy --var environment_region={environment_region} "
        f"--var environment_name={environment_name} --var account_type={account_type} "
        f"--var product_name={product_name} {var_file_option} {var_option}",
        env=workspace_env,
    )

    subprocess_run(f"terraform workspace select default", env=no_workspace_env)
    subprocess_run(
        f"terraform workspace delete {environment_name}", env=no_workspace_env
    )


def parse_datetime(str_value: str) -> datetime:
    return datetime.strptime(str_value, "%Y-%m-%dT%H:%M:%S")


@tf.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
@click.option(
    "--environment-region",
    default="us-east-1",
    help="Region where the Terraform states will be stored",
)
@click.option(
    "--start-time",
    # default=datetime.utcnow() - timedelta(hours=6),
    default=None,
    help="Start time for the metrics",
    type=parse_datetime,
)
@click.option(
    "--end-time",
    # default=datetime.utcnow(),
    default=None,
    help="End time for the metrics",
    type=parse_datetime,
)
def get_422_errors(account_name, environment_name, environment_region, start_time, end_time):
    import boto3

    alarm_name = f"{account_name}-{environment_name}-telemetry_api_422_rate_internal"
    cloudwatch_client = boto3.client("cloudwatch", region_name=environment_region)

    if not start_time or not end_time:
        start_time, end_time = get_last_422_errors_time_window(alarm_name, cloudwatch_client)

    error_values = get_422_errors(environment_name, start_time, end_time, cloudwatch_client)
    error_sum = sum(error_values)

    click.echo(f"Found {error_sum} 422 errors between {start_time} and {end_time} UTC")

    if error_sum == 0:
        click.echo("No 422 errors found")
        return

    # get trace ids from X-Ray
    xray_client = boto3.client("xray", region_name=environment_region)
    trace_summaries = get_xray_trace_summaries(environment_name, start_time, end_time, xray_client)
    trace_event_times = {trace_summary["Id"]: trace_summary["MatchedEventTime"] for trace_summary in trace_summaries}

    click.echo(f"Found {len(trace_summaries)} http requests/traces with 422 errors (requests are sampled by X-Ray so not all requests are returned)")

    batch_get_traces = xray_client.get_paginator("batch_get_traces")
    traces = {
        trace["Id"]: trace
        for trace_page in batch_get_traces.paginate(TraceIds=list(trace_event_times.keys()))
        for trace in trace_page["Traces"]
    }

    for trace_id, trace in traces.items():
        api_gateway_segment_request_id, lambda_segment_request_id = get_ids_from_xray_traces(trace)

        logs_client = boto3.client("logs", region_name=environment_region)
        logs = get_logs_from_cloudwatch(f"/aws/lambda/{environment_name}-telemetry", trace_id, api_gateway_segment_request_id, lambda_segment_request_id, trace_event_times[trace_id], logs_client)

        for log_line in logs:
            error = get_error_from_lambda_log_line(log_line)
            if error is not None:
                click.echo(error)


def get_last_422_errors_time_window(alarm_name: str, cloudwatch_client) -> (datetime, datetime):
    # get last ALARM state from Cloudwatch
    state_changes_to_alarm = [
        history_item
        for history_item in cloudwatch_client.describe_alarm_history(
            AlarmName=alarm_name,
            HistoryItemType="StateUpdate",
            ScanBy="TimestampDescending",
        )["AlarmHistoryItems"]
        if history_item["HistorySummary"] == "Alarm updated from OK to ALARM"
    ]

    if not state_changes_to_alarm:
        raise ClickException(f"Alarm {alarm_name} has never been in ALARM state")

    last_state_change_to_alarm = state_changes_to_alarm[0]["Timestamp"]

    start_time = last_state_change_to_alarm - timedelta(hours=2)
    end_time = last_state_change_to_alarm + timedelta(hours=2)

    return start_time, end_time


# TODO metric stats should be extracted from the alarm definition
def get_422_errors(environment_name: str, start_time: datetime, end_time: datetime, cloudwatch_client) -> List[int]:
    response = cloudwatch_client.get_metric_data(
        MetricDataQueries=[
            {
                "Id": "errors_422_count",
                "MetricStat": {
                    "Metric": {
                        "Namespace": "HydraSkynet/TelemetryIngest",
                        "MetricName": "422",
                        "Dimensions": [
                            {
                                "Name": "FunctionName",
                                "Value": f"{environment_name}-telemetry",
                            }
                        ],
                    },
                    "Period": 60,
                    "Stat": "Sum",
                },
                "ReturnData": True,
            },
        ],
        StartTime=start_time,
        EndTime=end_time,
    )

    values = response["MetricDataResults"][0]["Values"]
    return values


def get_xray_trace_summaries(environment_name: str, start_time: datetime, end_time: datetime, xray_client) -> List[dict]:
    filter_expression = (
        f'service(id(name: "{environment_name}-telemetry" , type: "AWS::Lambda" )) '
        f'and http.status != 201 and http.status != 200 and http.status != 403'
    )

    trace_summaries = xray_client.get_trace_summaries(
        StartTime=start_time,
        EndTime=end_time,
        TimeRangeType="Event",
        Sampling=False,
        FilterExpression=filter_expression,
    )['TraceSummaries']

    return trace_summaries


def get_ids_from_xray_traces(trace: dict) -> Tuple[str, str]:
    segments = trace["Segments"]

    segment_details = {
        detail["origin"]: detail
        for detail in (json.loads(segment["Document"]) for segment in segments)
    }

    api_gateway_segment_request_id = segment_details["AWS::ApiGateway::Stage"]["aws"]["api_gateway"]["request_id"]
    lambda_segment_request_id = segment_details["AWS::Lambda"]["aws"]["request_id"]

    return api_gateway_segment_request_id, lambda_segment_request_id


def get_logs_from_cloudwatch(log_group_name: str, trace_id: str, api_gateway_segment_request_id: str, lambda_segment_request_id: str, trace_time: datetime, logs_client):
    query_string = (
        f'fields @log, @timestamp, @message | filter @message like "{api_gateway_segment_request_id}" or @requestId = "{lambda_segment_request_id}" or @message like "{trace_id}" | sort @timestamp, @message desc'
    )

    query_id = logs_client.start_query(
        logGroupName=log_group_name,
        # trace time minus 1 minute to make sure we get all logs
        startTime=int((trace_time - timedelta(minutes=1)).timestamp() * 1000),
        # trace time plus 1 minute to make sure we get all logs
        endTime=int((trace_time + timedelta(minutes=1)).timestamp() * 1000),
        queryString=query_string,
    )["queryId"]

    # wait until query is done
    while True:
        response = logs_client.get_query_results(queryId=query_id)
        if response["status"] == "Complete":
            break
        time.sleep(1)

    return response["results"]


def get_error_from_lambda_log_line(log_line: dict) -> str:
    result_fields = {field["field"]: field["value"] for field in log_line}

    try:
        message = json.loads(result_fields["@message"])
    except json.decoder.JSONDecodeError:
        return None
    else:
        if message.get("message") == "Invalid data":
            return message["errors"]
        else:
            return None

