#!/usr/bin/env python3
import os
import click
import json
import sys
import re
from functools import partial
from click import ClickException

from api.glue import create_or_update_glue_table
from api.model_store import TelemetryModelS3ModelStore, TelemetryModelDynamoDBModelStore
from api.models import deserialize_store_model, serialize_api_model

if __name__ == '__main__':
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)

from utils import subprocess_run, env_add, env_drop, no_print_fn, current_aws_account, current_account_alias


@click.group()
def tf():
    pass


subprocess_run = partial(subprocess_run, print_fn=click.echo, cwd='deploy/game_pipeline', capture=False)


@tf.command()
@click.argument('pipeline-name')
@click.option('--pipeline-region', default='us-east-1', help='Region where the Terraform states will be stored')
@click.option('--exports-only', is_flag=True, help='Use this option to generate shell exports that you can source')
@click.option('--var-file', help='Terraform var file', type=click.Path(exists=True))
def apply(pipeline_name, pipeline_region, exports_only, var_file, env_variables={}):
    no_workspace_env = env_add(env_drop(os.environ, 'TF_WORKSPACE'), **env_variables)
    workspace_env = env_add(no_workspace_env, TF_WORKSPACE=pipeline_name)
    alias = current_account_alias()
    account = current_aws_account()

    # alias phxlabs-insights-dev-insights: phxlabs-insights-<account-name>
    # bucket phxlabs-insights-dev-ops: phxlabs-<account-name>-ops
    if alias and (match := re.search(r"phxlabs\-insights\-(?P<environment>.+)\-(?P<game>.+)", alias)):
        if not no_workspace_env["TERRAFORM_BACKEND_BUCKET"] == f"phxlabs-{match.group('game')}-{match.group('environment')}-ops":
            raise ClickException(f"Your current AWS credentials ({account} / {alias}) do not match the account "
                                 f"({no_workspace_env['TERRAFORM_BACKEND_BUCKET']}) you are trying to update. "
                                 f"Please update your credentials using AWS SSO, or switch to other environment.")

    subprocess_run(f'terraform init --reconfigure -backend-config=bucket={no_workspace_env["TERRAFORM_BACKEND_BUCKET"]}',
                   env=no_workspace_env, capture=True, print_fn=no_print_fn)

    workspaces = {raw_workspace.replace("*", "").strip()
                  for raw_workspace in subprocess_run(
                    f'terraform workspace list',
                    capture=True,
                    print_fn=no_print_fn,
                    env=no_workspace_env).stdout.decode("utf-8").split("\n")
                  if raw_workspace}

    if exports_only:
        if pipeline_name not in workspaces:
            raise ClickException(f"Pipeline {pipeline_name} does not exist in account {account}")

        outputs = json.loads(
            subprocess_run('terraform output -json', capture=True, print_fn=no_print_fn,
                           env=workspace_env).stdout.decode('utf-8').rstrip('\n'))
        exports = [f'export PIPELINE_NAME={pipeline_name}'] +\
                  [f'export {name.upper()}="{props["value"]}"' for name, props in outputs.items()]

        if __name__ == '__main__':
            click.echo("\n".join(exports))
            return
        else:
            return exports

    click.echo(f'Setup pipeline resources:\n'
               f'\tAccount  {account} ({alias if (alias := current_account_alias()) else "no alias defined for this account"})\n'
               f'\tRegion   {pipeline_region}\n'
               f'\tPipeline {pipeline_name}')
    click.confirm('Confirm?')

    if pipeline_name not in workspaces:
        subprocess_run(f'terraform workspace new {pipeline_name}', env=no_workspace_env)

    var_file_option = f'--var-file {os.path.abspath(var_file)}' if var_file else ''
    subprocess_run(f'terraform apply -var pipeline_region={pipeline_region} '
                   f'-var pipeline_name={pipeline_name} {var_file_option}',
                   env=workspace_env)


@tf.command()
@click.argument('pipeline-name')
@click.option('--pipeline-region', default='us-east-1', help='Region where the Terraform states will be stored')
def destroy(pipeline_name, pipeline_region):
    # TODO find out how to deal with lambda service that takes forever to delete ENIs: experience tells it takes between 10 to 45 minutes,
    # as long as the ENIs are not deleted, subnets cannot be deleted
    # see https://github.com/hashicorp/terraform-provider-aws/issues/10329
    # TODO check that s3 bucket is empty: https://docs.aws.amazon.com/AmazonS3/latest/userguide/empty-bucket.html
    # TODO check that glue database is empty

    workspace_env = env_add(os.environ, TF_WORKSPACE=pipeline_name)
    no_workspace_env = env_drop(workspace_env, 'TF_WORKSPACE')

    subprocess_run(f'terraform destroy -var pipeline_region={pipeline_region}',
                   env=workspace_env)

    subprocess_run(f'terraform workspace select default', env=no_workspace_env)
    subprocess_run(f'terraform workspace delete {pipeline_name}', env=no_workspace_env)


@tf.command()
@click.argument('s3-path')
@click.argument('dynamodb-table-name')
def migrate_models(s3_path, dynamodb_table_name):
    """
    ./deploy/game_pipeline.py migrate-models s3://$BUCKET_NAME/models/ $MODEL_STORE_LOCATION
    :param s3_path:
    :param dynamodb_table_name:
    :return:
    """
    click.echo(f"Test {s3_path} {dynamodb_table_name}")

    s3_store = TelemetryModelS3ModelStore(s3_path)
    dynamo_store = TelemetryModelDynamoDBModelStore(dynamodb_table_name, region=os.environ["AWS_REGION"])

    for model in s3_store.get_models():
        dynamo_store.save_model(model)


@tf.command()
@click.argument('s3-path')
@click.argument('glue-database-name')
def sync_dynamodb_models_to_glue(s3_path, glue_database_name, model_name=None):
    """
    ./deploy/game_pipeline.py sync-dynamodb-models-to-glue s3://$BUCKET_NAME/models/ $GLUE_DATABASE_NAME
    :param s3_path:
    :param glue_database_name:
    :param model_name:
    :return:
    """
    s3_store = TelemetryModelS3ModelStore(s3_path)

    models = s3_store.get_models() if model_name is None else [s3_store.get_model(model_name)]

    for model in models:
        click.echo(f"Syncing {model.name} glue table")
        response = create_or_update_glue_table(
            glue_database_name,
            model.name,
            model.s3_events_location,
            serialize_api_model(deserialize_store_model(model.json_schema), delete_parent_properties=False)
        )

        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            raise ClickException(f"Error response while creating/updating table {model.name}: {response}")



if __name__ == '__main__':
    tf()


