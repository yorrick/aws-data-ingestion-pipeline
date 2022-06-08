#!/usr/bin/env python3
import os

import boto3
import click
import json
import sys
import re
from functools import partial
from urllib.parse import urlparse

from botocore.config import Config
from botocore.exceptions import ClientError
from click import ClickException

from api.glue import create_or_update_glue_table
from api.model_store import TelemetryModelS3ModelStore, TelemetryModelDynamoDBModelStore, to_dynamodb_dict, Model, \
    to_data_dict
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
@click.option('--var', '-v', multiple=True)
def apply(pipeline_name, pipeline_region, exports_only, var_file, var, env_variables={}):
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

    click.echo(f'Setup pipeline resources using :\n'
               f'\tAccount  {account} ({alias or "no alias defined for this account"})\n'
               f'\tRegion   {pipeline_region}\n'
               f'\tPipeline {pipeline_name}')

    if pipeline_name not in workspaces:
        subprocess_run(f'terraform workspace new {pipeline_name}', env=no_workspace_env)

    var_file_option = f'--var-file {os.path.abspath(var_file)}' if var_file else ''
    var_option = " ".join(f"--var {v}" for v in var)
    subprocess_run(f'terraform apply -var pipeline_region={pipeline_region} '
                   f'-var pipeline_name={pipeline_name} {var_file_option} {var_option}',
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
@click.argument('glue-database-name')
def s3_to_dynamodb_model_migration(s3_path, dynamodb_table_name, glue_database_name):
    """
    ./deploy/game_pipeline.py s3-to-dynamodb-model-migration s3://$BUCKET_NAME/models/ $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
    :param s3_path:
    :param dynamodb_table_name:
    :param glue_database_name:
    :return:
    """
    sync_s3_events_location_and_version(s3_path)
    migrate_models(s3_path, dynamodb_table_name)
    _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name)


def sync_s3_events_location_and_version(s3_path):
    store = TelemetryModelS3ModelStore(s3_path)

    for model in store.get_models():
        click.echo(f"Syncing s3_events_location and version for model {model.name} in S3")
        store.save_model(Model(
            name=model.name,
            json_schema=model.json_schema,
            # s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/ping_sku/v2022-05-19_18-49-43/
            version=model.s3_events_location.strip("/").split("/")[-1],
            s3_events_location=model.s3_events_location
        ))


def migrate_models(s3_path, dynamodb_table_name):
    s3_store = TelemetryModelS3ModelStore(s3_path)
    click.echo(f"Truncating table {dynamodb_table_name}")
    truncate_table(dynamodb_table_name)
    dynamo_store = TelemetryModelDynamoDBModelStore(dynamodb_table_name, region=os.environ["AWS_REGION"])

    for model in s3_store.get_models():
        click.echo(f"Migrate model {model.name} from S3 to DynamoDB")
        dynamo_store.save_model(model)


@tf.command()
@click.argument('dynamodb-table-name')
@click.argument('glue-database-name')
def sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name):
    """
    ./deploy/game_pipeline.py sync-dynamodb-models-to-glue $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
    :param dynamodb_table_name:
    :param glue_database_name:
    :param model_name:
    :return:
    """
    return _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name)


def _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name):
    store = TelemetryModelDynamoDBModelStore(dynamodb_table_name, region=os.environ["AWS_REGION"])
    models = store.get_models()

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


@tf.command()
@click.argument('dynamodb-table-name')
@click.argument('model-name')
@click.argument('version')
@click.argument('glue-database-name')
def restore_model_version(dynamodb_table_name, model_name, version, glue_database_name):
    """
    ./deploy/game_pipeline.py restore-model-version $MODEL_STORE_LOCATION ping <version> $GLUE_DATABASE_NAME
    :param dynamodb_table_name:
    :param model_name:
    :param version:
    :param glue_database_name:
    :return:
    """
    client = boto3.client("dynamodb", config=Config(region_name=os.environ["AWS_REGION"]))

    response = client.query(
        TableName=dynamodb_table_name,
        KeyConditionExpression='event_name = :event_name AND version = :version',
        ExpressionAttributeValues=to_dynamodb_dict({
            ':event_name': model_name,
            ':version': version
        })["M"],
        ConsistentRead=True
    )

    item = to_data_dict(response["Items"][0])

    if len(response["Items"]) == 0:
        raise ClickException(f"Could not find model '{model_name}' with version '{version}'")

    store = TelemetryModelDynamoDBModelStore(dynamodb_table_name, region=os.environ["AWS_REGION"])
    model = Model(
        name=model_name,
        version=item["version"],
        json_schema=item["json_schema"],
        s3_events_location=item["s3_events_location"]
    )

    click.echo(f"Setting alias to 'current' for model '{model.name} {model.version}")
    store.save_model(model)

    click.echo(f"Updating Glue table '{model.name}'")
    response = create_or_update_glue_table(
        glue_database_name,
        model.name,
        model.s3_events_location,
        serialize_api_model(deserialize_store_model(model.json_schema), delete_parent_properties=False)
    )

    if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
        raise ClickException(f"Error response while creating/updating table {model_name}: {response}")


def truncate_table(table_name):
    dynamo = boto3.resource('dynamodb', config=Config(region_name='us-east-1'))
    table = dynamo.Table(table_name)

    # get the table keys
    tableKeyNames = [key.get("AttributeName") for key in table.key_schema]

    # Only retrieve the keys for each item in the table (minimize data transfer)
    projectionExpression = ", ".join('#' + key for key in tableKeyNames)
    expressionAttrNames = {'#' + key: key for key in tableKeyNames}

    page = table.scan(ProjectionExpression=projectionExpression, ExpressionAttributeNames=expressionAttrNames)
    with table.batch_writer() as batch:
        while page["Count"] > 0:
            # Delete items in batches
            for itemKeys in page["Items"]:
                batch.delete_item(Key=itemKeys)
            # Fetch the next page
            if 'LastEvaluatedKey' in page:
                page = table.scan(
                    ProjectionExpression=projectionExpression, ExpressionAttributeNames=expressionAttrNames,
                    ExclusiveStartKey=page['LastEvaluatedKey'])
            else:
                break


@tf.command()
@click.argument('s3-path')
@click.argument('dynamodb-table-name')
@click.argument('glue-database-name')
def migrate_s3_data_for_new_partition_schema(s3_path, dynamodb_table_name, glue_database_name):
    """
    ./deploy/game_pipeline.py migrate-s3-data-for-new-partition-schema "$FIREHOSE_OUTPUT_PATH" $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
    :param s3_path:
    :param dynamodb_table_name:
    :param glue_database_name:
    :return:
    """
    resource = boto3.resource("s3")

    url = urlparse(s3_path)
    bucket = url.hostname
    prefix = url.path[1:]

    keys = list(get_all_keys(bucket, prefix))
    keys_set = set(keys)
    sources_targets = {k: get_new_key(k) for k in keys}

    to_copy = {key: new_key for key, new_key in sources_targets.items()
               if new_key is not None and new_key not in keys_set}

    copied = 0
    click.echo(f"Migrating data stored in {s3_path} to Hive partitioning")
    for key, new_key in to_copy.items():
        resource.Object(bucket, new_key).copy_from(CopySource={"Bucket": bucket, "Key": key})
        copied += 1
        print(f"{str(copied).rjust(4)} / {str(len(to_copy)).rjust(4)}", end='\r')

    click.echo(f"Migrating Glue tables to Hive partitioning")
    store = TelemetryModelDynamoDBModelStore(dynamodb_table_name, region=os.environ["AWS_REGION"])
    models = store.get_models()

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


@tf.command()
@click.argument('s3-path')
def delete_old_s3_data(s3_path: str):
    """
    ./deploy/game_pipeline.py delete-old-s3-data "$FIREHOSE_OUTPUT_PATH"
    :param s3_path:
    :return:
    """
    resource = boto3.resource("s3")

    url = urlparse(s3_path)
    bucket = url.hostname
    prefix = url.path[1:]

    keys = list(get_all_keys(bucket, prefix))
    sources_targets = {k: get_new_key(k) for k in keys}
    to_delete = [key for key, new_key in sources_targets.items() if new_key is not None]

    deleted = 1
    click.echo(f"Deleting {len(to_delete)} files that do not match Hive partitioning")
    for key in to_delete:
        resource.Object(bucket, key).delete()
        print(f"\r{str(deleted).rjust(4)} / {str(len(to_delete)).rjust(4)}", end='')
        deleted += 1
    click.echo("\n")

    click.echo("Done")


def get_new_key(key: str) -> str:
    # events-partitioned/client_connection_result/v2022-05-13_15-09-44/2022/06/02/19/dev-telemetry-6-2022-06-02-19-30-45-a2d38b3c-3647-3d05-850e-6d94328f39df
    firehose_re = r"^events\-partitioned/(?P<model>[^/]+)/(?P<version>[^/]+)/(?P<year>\d{4})/(?P<month>\d{2})/(?P<day>\d{2})/(?P<hour>\d{2})/(?P<filename>.+)$"

    if match := re.search(firehose_re, key):
        model = match.group("model")
        version = match.group("version")
        year = match.group("year")
        month = match.group("month")
        day = match.group("day")
        hour = match.group("hour")
        filename = match.group("filename")
        return f"events-partitioned/{model}/{version}/day={year}-{month}-{day}/hour={hour}/{filename}"
    else:
        return None


def get_all_keys(bucket: str, prefix: str):
    prefix = prefix.strip("/") + "/"
    paginator = boto3.client("s3").get_paginator('list_objects')
    return (obj["Key"] for page in paginator.paginate(Bucket=bucket, Prefix=prefix) for obj in page["Contents"])


if __name__ == '__main__':
    tf()
