import json
import os
import sys
from typing import Dict
from datetime import datetime

from ops_account.response_plans_automations.data_loss.ingest_get_422_errors_automation import (
    _get_422_errors,
)

import click
from functools import partial
from click import ClickException

from ops_account.response_plans_automations.data_not_ready_for_processing.ingest_get_extra_fields_logs import (
    _get_extra_fields_logs,
)


from ops_account.response_plans_automations.data_not_ready_for_processing.ingest_publish_extra_field_errors_to_slack import (
    _publish_extra_field_errors_to_slack,
)
from ops_account.response_plans_automations.data_processing_dbt_query_execution_issue.get_dbt_logs import (
    _get_dbt_logs,
)
from ops_account.response_plans_automations.get_incident_context import (
    _get_incident_context,
)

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
@click.argument("incident-arn")
def get_422_errors(incident_arn: str):
    incident_context = _get_incident_context(incident_arn)
    print(incident_context)

    log_errors = _get_422_errors(
        incident_context["alarm_name"],
        incident_context["environment_name"],
        os.environ["AWS_REGION"],
        incident_context["latest_alarm_state_change"],
    )
    click.echo(
        f"422 errors from {log_errors['logs_start_time']} to {log_errors['logs_end_time']} UTC in log group {log_errors['log_group_name']} (metric indicates {log_errors['total_422_errors']} errors, {log_errors['total_error_logs']} errors were found in logs)"
    )

    # sorted by count desc
    for error_count in log_errors["error_counts"]:
        error_count = json.loads(error_count)
        click.echo(f"{error_count['count']}x {error_count['error']}")


@tf.command()
@click.argument("incident-arn")
def get_incident_context(incident_arn: str):
    context = _get_incident_context(incident_arn)
    click.echo(
        f"Context for incident {incident_arn}:\n {json.dumps(context, indent=2)}"
    )


@tf.command()
@click.argument("account-name", envvar="ACCOUNT_NAME")
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
def get_dbt_logs(account_name, environment_name):
    logs = _get_dbt_logs(account_name, environment_name, os.environ["AWS_REGION"])
    click.echo(
        f"DBT logs from {logs['logs_start_time']} to {logs['logs_end_time']} UTC"
    )
    click.echo(f"Task ARN: {logs['ecs_task_arn']}")

    for error in logs["errors"]:
        error = json.loads(error)
        click.echo(f"{error['timestamp']} - {error['message']}")


@tf.command()
@click.argument("incident-arn")
def get_extra_fields_logs(incident_arn: str):
    incident_context = _get_incident_context(incident_arn)

    logs = _get_extra_fields_logs(
        incident_context["alarm_name"],
        incident_context["account_name"],
        incident_context["environment_name"],
        incident_context["latest_alarm_state_change"],
        os.environ["AWS_REGION"],
    )

    for error in logs["errors"]:
        error = json.loads(error)
        click.echo(
            f"{error['ingest_timestamp']} - {error['model']} - {error['fields']}"
        )

    for model, fields in logs["counts_by_model"].items():
        click.echo(f"{model} - {fields}")


@tf.command()
@click.argument("sns-topic-arn")
def publish_extra_fields_logs_to_slack(
    sns_topic_arn: str,
):
    _publish_extra_field_errors_to_slack(
        "fake-analysts-slack-group-id",
        os.environ["ACCOUNT_ID"],
        os.environ["AWS_REGION"],
        os.environ["ACCOUNT_NAME"],
        os.environ["ENVIRONMENT_NAME"],
        "fake-incident-arn",
        sns_topic_arn,
        json.dumps({"fake_model_from_test_script": {"fake_field": 1}}),
        "fake_log_group_name",
    )
