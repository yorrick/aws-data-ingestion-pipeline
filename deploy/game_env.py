import json
import os
import sys
import time
from typing import Dict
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

    # TODO we could actually get the last time the alarm went into error
    alarm_name = f"{account_name}-{environment_name}-telemetry_api_422_rate_internal"
    cloudwatch_client = boto3.client("cloudwatch", region_name=environment_region)

    if not start_time or not end_time:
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

    # get errors_422_count from Cloudwatch metrics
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
    error_sum = sum(values)

    click.echo(f"Found {error_sum} 422 errors between {start_time} and {end_time} UTC")

    if error_sum == 0:
        click.echo("No 422 errors found")
        return

    # get trace ids from X-Ray
    xray_client = boto3.client("xray", region_name=environment_region)
    filter_expression = (
        f'service(id(name: "{environment_name}-telemetry" , type: "AWS::Lambda" )) '
        f'and http.status != 201 and http.status != 200 and http.status != 403'
    )

    response = xray_client.get_trace_summaries(
        StartTime=start_time,
        EndTime=end_time,
        TimeRangeType="Event",
        Sampling=False,
        FilterExpression=filter_expression,
    )

    click.echo(f"Found {len(response['TraceSummaries'])} http requests/traces with 422 errors (requests are sampled by X-Ray so not all requests are returned)")

    for trace_summary in response["TraceSummaries"]:
        trace_id = trace_summary["Id"]
        trace_time = trace_summary["MatchedEventTime"]

        # get trace detail
        response = xray_client.batch_get_traces(
            TraceIds=[trace_id],
        )

        segments = response["Traces"][0]["Segments"]

        segment_details = {
            detail["origin"]: detail
            for detail in (json.loads(segment["Document"]) for segment in segments)
        }

        api_gateway_segment_request_id = segment_details["AWS::ApiGateway::Stage"]["aws"]["api_gateway"]["request_id"]
        lambda_segment_request_id = segment_details["AWS::Lambda"]["aws"]["request_id"]

        # click.echo(f"Trace id: {trace_id}")
        # click.echo(f"Api gateway request id: {api_gateway_segment_request_id}")
        # click.echo(f"Lambda request id: {lambda_segment_request_id}")

        # get logs from Cloudwatch
        logs_client = boto3.client("logs", region_name=environment_region)
        query_string = (
            f'fields @log, @timestamp, @message | filter @message like "{api_gateway_segment_request_id}" or @requestId = "{lambda_segment_request_id}" or @message like "{trace_id}" | sort @timestamp, @message desc'
        )

        query_id = logs_client.start_query(
            logGroupName=f"/aws/lambda/{environment_name}-telemetry",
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
            # click.echo(f"Waiting for query to complete... {response['status']}")
            time.sleep(1)

        # click.echo(f"Found {len(response['results'])} log lines")

        for result in response["results"]:
            result_fields = {field["field"]: field["value"] for field in result}

            try:
                message = json.loads(result_fields["@message"])
            except json.decoder.JSONDecodeError:
                continue
            else:
                if message.get("message") == "Invalid data":
                    click.echo(message["errors"])



    # aws xray get-trace-summaries --start-time '2023-11-18T03:00:00-05:00' --end-time '2023-11-18T09:00:00-05:00' --filter-expression 'service(id(name: "ember.telemetry.phxservices.net/" , type: "AWS::ApiGateway::Stage" )) and http.status != 201 and http.status != 200 and http.status != 403' | jq '.TraceSummaries[].Id'

    # xray_client = boto3.client("xray")
    # response = xray_client.get_trace_summaries(
    #     StartTime=datetime(2023, 11, 18, 3, 0, 0),
