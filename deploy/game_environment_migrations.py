#!/usr/bin/env python3
import json
import os
import glob
from typing import List

import boto3
import click
import sys
import re
from urllib.parse import urlparse
from datetime import datetime, timedelta
import tempfile

from botocore.config import Config
from click import ClickException

from api.glue import create_or_update_glue_table
from api.model_store import (
    TelemetryModelDynamoDBModelStore,
    to_dynamodb_dict,
    Model,
    to_data_dict,
)
from api.models import deserialize_store_model, serialize_api_model
from google.cloud import bigquery

from glue.partition_manager import (
    get_partitions_to_create,
    create_partitions_for_table,
    disjoint_window,
)
from utils import subprocess_run


TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


if __name__ == "__main__":
    deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, deploy_dir)


@click.group()
def tf():
    pass


@tf.command()
@click.argument("dynamodb-table-name")
@click.argument("glue-database-name")
def sync_models(dynamodb_table_name: str, glue_database_name: str):
    """
    ./deploy/game_environment_migrations.py sync-models $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
    :param dynamodb_table_name:
    :param glue_database_name:
    :return:
    """
    _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name)


@tf.command()
@click.argument("bq-table")
@click.option("--since-days", type=int, default=None)
@click.argument("gcs-prefix")
@click.argument("glue-database-name")
def copy_events_from_bq_to_athena(
    bq_table: str, gcs_prefix: str, glue_database_name: str, since_days: int
):
    """
    ./deploy/game_environment_migrations.py copy-events-from-bq-to-athena fae-farm-prototyping.telemetry_events.client_performance 1 gs://ember-dev-main-phxlabs-telemetry/exports/ $GLUE_DATABASE_NAME
    :param bq_ingestion_days:
    :param bq_table:
    :param days:
    :param gcs_prefix:
    :param glue_database_name:
    :return:
    """
    click.confirm("This will override data in S3/Athena, confirm?")

    bq_client = bigquery.Client()
    now = datetime.utcnow()
    project, dataset_id, table_name = bq_table.split(".")

    click.echo(f"Exporting BQ table {bq_table} to GCS {gcs_prefix}")
    gcs_path = bq_export(
        bq_client, project, dataset_id, table_name, since_days, gcs_prefix, now
    )
    click.echo(
        "Exported {}:{}.{} to {}".format(project, dataset_id, table_name, gcs_path)
    )

    local_path = tempfile.mkdtemp()
    click.echo(f"Downloading BigQuery dump to {local_path}")
    subprocess_run(f"gsutil -m cp -r {gcs_path} {local_path}")
    click.echo(f"Downloaded BigQuery dump to {local_path}")

    glue_client = boto3.client(
        "glue", config=Config(region_name=os.environ["AWS_REGION"])
    )
    glue_table = glue_client.get_table(DatabaseName=glue_database_name, Name=table_name)
    s3_prefix = glue_table["Table"]["StorageDescriptor"]["Location"]
    click.echo(f"Uploading dump {local_path} to {s3_prefix}")
    _upload_to_s3_with_partitioning(s3_prefix, local_path)
    click.echo(f"Uploaded dump {local_path} to {s3_prefix}")


def _upload_to_s3_with_partitioning(s3_prefix, local_path):
    s3_resource = boto3.resource("s3")
    subprocess_run(f"aws s3 rm --rec {s3_prefix}")

    for filename in glob.glob(os.path.join(local_path, "*.json")):
        with open(filename, "r", encoding="utf-8") as f:
            current_file_path = None
            current_file_content = []

            for line in f:
                event = json.loads(line)

                ts = datetime.strptime(event["timestamp"], TIMESTAMP_FORMAT)
                day = ts.strftime("%Y-%m-%d")
                hour = ts.strftime("%H")

                target_path = f"{s3_prefix.rstrip('/')}/day={day}/hour={hour}/{filename.split('/')[-1]}"

                if target_path == current_file_path:
                    current_file_content.append(line)
                else:
                    if current_file_path is not None:
                        # upload to s3
                        url = urlparse(target_path)
                        bucket = url.hostname
                        path = url.path[1:]
                        s3_resource.Object(bucket, path).put(
                            Body="".join(current_file_content).encode("utf-8")
                        )

                        current_file_path = target_path
                        current_file_content = []
                    else:
                        current_file_path = target_path
                        current_file_content = [line]


def bq_table_columns(client, project, schema, table):
    query_job = client.query(
        f"""
        select * 
        from `{project}.{schema}.INFORMATION_SCHEMA.COLUMNS`
        where table_name = '{table}';
    """
    )
    return {
        row.column_name: row
        for row in query_job.result()
        if not row.column_name == "_PARTITIONTIME"
    }


def bq_export(bq_client, project, dataset_id, table_name, days, gcs_bucket_path, now):
    columns = bq_table_columns(bq_client, project, dataset_id, table_name)
    columns.pop("timestamp")

    tmp_table_name = f"{project}.{dataset_id}.{table_name}_tmp"
    dataset_ref = bigquery.DatasetReference(project, dataset_id)
    tmp_table_ref = dataset_ref.table(tmp_table_name.split(".")[-1])

    location = bq_client.get_dataset(
        bigquery.DatasetReference(project, dataset_id)
    ).location

    ts_statement = (
        f"WHERE DATE(timestamp) >= '{(now - timedelta(days=days)).strftime('%Y-%m-%d')}'"
        if days is not None
        else ""
    )

    query = (
        f"SELECT "
        f"  FORMAT_TIMESTAMP('%Y-%m-%d %H:%M:%E6S', timestamp) as timestamp, "
        f'  "{table_name}" as event_name, '
        f"  {', '.join(columns.keys())} "
        f"FROM `{project}.{dataset_id}.{table_name}` "
        f"{ts_statement}"
        f"ORDER BY timestamp ASC"
    )

    click.echo(f"Running query: {query}")

    query_job = bq_client.query(
        query,
        location=location,
        job_config=bigquery.QueryJobConfig(
            destination=tmp_table_ref,
            write_disposition=bigquery.WriteDisposition.WRITE_TRUNCATE,
        ),
    )
    query_job.result()

    gcs_path = f"{gcs_bucket_path.rstrip('/')}/{project}.{dataset_id}.{table_name}/{now.strftime('%Y-%m-%d_%H:%M:%S')}/export-*.json"
    extract_job = bq_client.extract_table(
        tmp_table_ref,
        gcs_path,
        location=location,
        job_config=bigquery.job.ExtractJobConfig(
            # print_header=False,
            # destination_format=bigquery.DestinationFormat.CSV,
            destination_format=bigquery.DestinationFormat.NEWLINE_DELIMITED_JSON,
        ),
    )

    extract_job.result()

    return gcs_path


class CustomJSONEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, datetime):
            return datetime.strftime(obj, TIMESTAMP_FORMAT)
        return json.JSONEncoder.default(self, obj)


@tf.command()
@click.argument("dynamodb-table-name")
@click.argument("glue-database-name")
def sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name):
    """
    ./deploy/game_environment_migrations.py sync-dynamodb-models-to-glue $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
    :param dynamodb_table_name:
    :param glue_database_name:
    :param model_name:
    :return:
    """
    return _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name)


def _sync_dynamodb_models_to_glue(dynamodb_table_name, glue_database_name):
    store = TelemetryModelDynamoDBModelStore(
        dynamodb_table_name, region=os.environ["AWS_REGION"]
    )
    models = store.get_models()

    for model in models:
        click.echo(f"Syncing {model.name} glue table")
        response = create_or_update_glue_table(
            glue_database_name,
            model.name,
            model.s3_events_location,
            serialize_api_model(
                deserialize_store_model(model.json_schema),
                delete_parent_properties=False,
            ),
        )

        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            raise ClickException(
                f"Error response while creating/updating table {model.name}: {response}"
            )


@tf.command()
@click.argument("dynamodb-table-name")
@click.argument("model-name")
@click.argument("version")
@click.argument("glue-database-name")
def restore_model_version(dynamodb_table_name, model_name, version, glue_database_name):
    """
    ./deploy/game_environment_migrations.py restore-model-version $MODEL_STORE_LOCATION ping <version> $GLUE_DATABASE_NAME
    :param dynamodb_table_name:
    :param model_name:
    :param version:
    :param glue_database_name:
    :return:
    """
    client = boto3.client(
        "dynamodb", config=Config(region_name=os.environ["AWS_REGION"])
    )

    response = client.query(
        TableName=dynamodb_table_name,
        KeyConditionExpression="event_name = :event_name AND version = :version",
        ExpressionAttributeValues=to_dynamodb_dict(
            {":event_name": model_name, ":version": version}
        )["M"],
        ConsistentRead=True,
    )

    item = to_data_dict(response["Items"][0])

    if len(response["Items"]) == 0:
        raise ClickException(
            f"Could not find model '{model_name}' with version '{version}'"
        )

    store = TelemetryModelDynamoDBModelStore(
        dynamodb_table_name, region=os.environ["AWS_REGION"]
    )
    model = Model(
        name=model_name,
        version=item["version"],
        json_schema=item["json_schema"],
        s3_events_location=item["s3_events_location"],
    )

    click.echo(f"Setting alias to 'current' for model '{model.name} {model.version}")
    store.save_model(model)

    click.echo(f"Updating Glue table '{model.name}'")
    response = create_or_update_glue_table(
        glue_database_name,
        model.name,
        model.s3_events_location,
        serialize_api_model(
            deserialize_store_model(model.json_schema), delete_parent_properties=False
        ),
    )

    if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
        raise ClickException(
            f"Error response while creating/updating table {model_name}: {response}"
        )


def truncate_table(table_name):
    dynamo = boto3.resource("dynamodb", config=Config(region_name="us-east-1"))
    table = dynamo.Table(table_name)

    # get the table keys
    tableKeyNames = [key.get("AttributeName") for key in table.key_schema]

    # Only retrieve the keys for each item in the table (minimize data transfer)
    projectionExpression = ", ".join("#" + key for key in tableKeyNames)
    expressionAttrNames = {"#" + key: key for key in tableKeyNames}

    page = table.scan(
        ProjectionExpression=projectionExpression,
        ExpressionAttributeNames=expressionAttrNames,
    )
    with table.batch_writer() as batch:
        while page["Count"] > 0:
            # Delete items in batches
            for itemKeys in page["Items"]:
                batch.delete_item(Key=itemKeys)
            # Fetch the next page
            if "LastEvaluatedKey" in page:
                page = table.scan(
                    ProjectionExpression=projectionExpression,
                    ExpressionAttributeNames=expressionAttrNames,
                    ExclusiveStartKey=page["LastEvaluatedKey"],
                )
            else:
                break


@tf.command()
@click.argument("s3-path")
@click.argument("dynamodb-table-name")
@click.argument("glue-database-name")
def migrate_s3_data_for_new_partition_schema(
    s3_path, dynamodb_table_name, glue_database_name
):
    """
    ./deploy/game_environment_migrations.py migrate-s3-data-for-new-partition-schema "$FIREHOSE_OUTPUT_PATH" $MODEL_STORE_LOCATION $GLUE_DATABASE_NAME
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

    to_copy = {
        key: new_key
        for key, new_key in sources_targets.items()
        if new_key is not None and new_key not in keys_set
    }

    copied = 0
    click.echo(f"Migrating data stored in {s3_path} to Hive partitioning")
    for key, new_key in to_copy.items():
        resource.Object(bucket, new_key).copy_from(
            CopySource={"Bucket": bucket, "Key": key}
        )
        copied += 1
        print(f"{str(copied).rjust(4)} / {str(len(to_copy)).rjust(4)}", end="\r")

    click.echo(f"Migrating Glue tables to Hive partitioning")
    store = TelemetryModelDynamoDBModelStore(
        dynamodb_table_name, region=os.environ["AWS_REGION"]
    )
    models = store.get_models()

    for model in models:
        click.echo(f"Syncing {model.name} glue table")
        response = create_or_update_glue_table(
            glue_database_name,
            model.name,
            model.s3_events_location,
            serialize_api_model(
                deserialize_store_model(model.json_schema),
                delete_parent_properties=False,
            ),
        )

        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            raise ClickException(
                f"Error response while creating/updating table {model.name}: {response}"
            )


@tf.command()
@click.argument("s3-path")
def delete_old_s3_data(s3_path: str):
    """
    ./deploy/game_environment_migrations.py delete-old-s3-data "$FIREHOSE_OUTPUT_PATH"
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
        print(f"\r{str(deleted).rjust(4)} / {str(len(to_delete)).rjust(4)}", end="")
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
    paginator = boto3.client("s3").get_paginator("list_objects")

    return (
        obj["Key"]
        for page in paginator.paginate(Bucket=bucket, Prefix=prefix)
        for obj in page.get("Contents", [])
    )


@tf.command()
@click.argument("glue-database-name")
@click.option("--table-name")
def create_glue_table_partitions(glue_database_name: str, table_name: str):
    """
    ./deploy/game_environment_migrations.py create-glue-table-partitions $GLUE_DATABASE_NAME
    """
    glue_client = boto3.client(
        "glue", config=Config(region_name=os.environ["AWS_REGION"])
    )

    tables = (
        glue_client.get_tables(DatabaseName=glue_database_name)["TableList"]
        if table_name is None
        else [
            glue_client.get_table(DatabaseName=glue_database_name, Name=table_name)[
                "Table"
            ]
        ]
    )

    for table_input in tables:
        table_name = table_input["Name"]

        potential_table_partitions = get_potential_table_partitions_from_s3(
            table_input["StorageDescriptor"]["Location"]
        )
        all_partitions_to_create = get_partitions_to_create(
            glue_client, glue_database_name, table_name, potential_table_partitions
        )

        if all_partitions_to_create:
            click.echo(
                f"Creating {len(all_partitions_to_create)} partitions for {table_name} at {table_input['StorageDescriptor']['Location']}"
            )

            for partitions_to_create in disjoint_window(all_partitions_to_create, 100):
                create_partitions_for_table(
                    glue_client, glue_database_name, table_name, partitions_to_create
                )

            click.echo(
                f"Created {len(all_partitions_to_create)} partitions for table {table_name}"
            )

        # Disable partition projection AFTER creating the partitions so data is always available
        if table_input["Parameters"].get("projection.enabled") == "true":
            toggle_partition_projection(
                glue_client, glue_database_name, table_input, enable=False
            )
            click.echo(f"Disabled partition projection for {table_name} table")


def toggle_partition_projection(
    glue_client, glue_database_name, table_input, enable: bool
):
    table_input["Parameters"]["projection.enabled"] = json.dumps(enable)

    new_table_input = {
        k: v
        for k, v in table_input.items()
        if k
        in [
            "Name",
            "Description",
            "Owner",
            "StorageDescriptor",
            "TableType",
            "Parameters",
            "PartitionKeys",
        ]
    }

    return glue_client.update_table(
        DatabaseName=glue_database_name,
        TableInput=new_table_input,
    )


def _partition_input(partition_path: str, schema) -> str:
    pattern = f".+/day=(?P<day>\d{{4}}-\d{{2}}-\d{{2}})/hour=(?P<hour>\d{{2}})/"

    m = re.match(pattern, partition_path)
    return {
        "Values": [
            m.group("day"),
            m.group("hour"),
        ],
        "StorageDescriptor": {
            "Location": partition_path,
            "InputFormat": schema["InputFormat"],
            "OutputFormat": schema["OutputFormat"],
            "SerdeInfo": schema["SerdeInfo"],
        },
    }


def get_potential_table_partitions_from_s3(s3_url: str) -> List[str]:
    url = urlparse(s3_url)
    bucket = url.hostname
    prefix = url.path[1:]

    keys = list(get_all_keys(bucket, prefix))
    pattern = f"(?P<partitionpath>{prefix.rstrip('/')}/day=\d{{4}}-\d{{2}}-\d{{2}}/hour=\d{{2}}/)(?P<filename>.+)"

    return set(
        f"s3://{bucket}/{m.group('partitionpath')}"
        for k in keys
        if (m := re.match(pattern, k))
    )


if __name__ == "__main__":
    tf()
