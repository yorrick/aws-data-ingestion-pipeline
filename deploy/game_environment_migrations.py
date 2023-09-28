#!/usr/bin/env python3
import fnmatch
import json
import os
import glob
from collections import defaultdict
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

from google.cloud import bigquery


deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
sys.path.insert(0, deploy_dir)


from utils import subprocess_run, current_aws_account, no_print_fn

TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"


if __name__ == "__main__":
    ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
    sys.path.insert(0, ROOT_DIR)


@click.group()
def group():
    pass


RESOURCES_TO_MIGRATE = {
    ("aws_acm_certificate", "game_telemetry_phxservices_net"): "ingest_api",
    ("aws_acm_certificate_validation", "game_telemetry_phxservices_net"): "ingest_api",
    ("aws_api_gateway_base_path_mapping", "telemetry"): "ingest_api",
    ("aws_api_gateway_domain_name", "telemetry"): "ingest_api",
    (
        "aws_route53_record",
        "game_telemetry_phxservices_net_validation",
    ): "ingest_api_validation",
    ("aws_route53_record", "telemetry"): "ingest_api",
    ("aws_route53_zone", "game_telemetry_phxservices_net"): "ingest_api",
    ("aws_api_gateway_usage_plan_key", "telemetry"): "ingest_api",
    ("aws_api_gateway_api_key", "telemetry"): "ingest_api",
}


@group.command()
@click.argument("environment-alias-name", envvar="ENVIRONMENT_ALIAS_NAME")
@click.argument("environment-name", envvar="ENVIRONMENT_NAME")
def migrate_dns_resources(environment_alias_name, environment_name):
    """Migrate DNS related resources from environment TF state to environment alias TF state"""
    subprocess_run(
        f"aws s3 cp s3://phxlabs-ops-{current_aws_account()}-us-east-1/{environment_alias_name}/environment_alias tmp/"
    )
    subprocess_run(
        f"aws s3 cp s3://phxlabs-ops-{current_aws_account()}-us-east-1/{environment_name}/environment tmp/"
    )

    with open("tmp/environment_alias", "r", encoding="utf-8") as f:
        environment_alias = json.load(f)
    with open("tmp/environment", "r", encoding="utf-8") as f:
        environment = json.load(f)

    from copy import deepcopy

    add_resources_to_environment_alias(environment_alias, deepcopy(environment))
    remove_resources_from_environment(environment)

    with open("tmp/environment_alias", "w", encoding="utf-8") as f:
        json.dump(environment_alias, f, indent=2)
    with open("tmp/environment", "w", encoding="utf-8") as f:
        json.dump(environment, f, indent=2)

    subprocess_run(
        f"aws s3 cp tmp/environment_alias s3://phxlabs-ops-{current_aws_account()}-us-east-1/{environment_alias_name}/environment_alias"
    )
    subprocess_run(
        f"aws s3 cp tmp/environment s3://phxlabs-ops-{current_aws_account()}-us-east-1/{environment_alias_name}/environment"
    )


def remove_resources_from_environment(environment):
    resources = []
    for resource in environment["resources"]:
        # click.echo(f'{resource["type"]}, {resource["name"]}')

        for instance in resource["instances"]:
            if "dependencies" not in instance:
                continue

            # delete migrated resources from dependencies
            dependencies = []
            for dependency in instance["dependencies"]:
                if tuple(dependency.split(".")) not in RESOURCES_TO_MIGRATE.keys():
                    dependencies.append(dependency)
            instance["dependencies"] = dependencies

        if (resource["type"], resource["name"]) not in RESOURCES_TO_MIGRATE.keys():
            resources.append(resource)

    environment["resources"] = resources


def add_resources_to_environment_alias(environment_alias, environment):
    environment_alias["resources"] = []

    for (
        resource_type,
        resource_name,
    ), new_resource_name in RESOURCES_TO_MIGRATE.items():
        resource = find_resource(resource_type, resource_name, environment)
        if resource is None:
            raise ClickException(f"Resource {resource_type}.{resource_name} not found")

        resource["name"] = new_resource_name

        for instance in resource["instances"]:
            if resource_type in (
                "aws_api_gateway_api_key",
                "aws_api_gateway_usage_plan_key",
            ):
                instance["attributes"]["name"] = instance["attributes"]["name"].replace(
                    resource_name, new_resource_name
                )

            if "dependencies" in instance:
                instance["dependencies"] = update_instance_dependencies(instance)

        environment_alias["resources"].append(resource)


def update_instance_dependencies(instance):
    dependencies = []
    for dependency_name in instance["dependencies"]:
        if (r := tuple(dependency_name.split("."))) in RESOURCES_TO_MIGRATE:
            new_dependency_name = f"{r[0]}.{RESOURCES_TO_MIGRATE[r]}"
            dependencies.append(new_dependency_name)
    return dependencies


def find_resource(resource_type, resource_name, tf_state):
    for resource in tf_state["resources"]:
        if resource["type"] == resource_type and resource["name"] == resource_name:
            return resource
    return None


@group.command()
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


@group.command()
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


@group.command()
@click.argument("s3-path")
def remove_duplicates(s3_path: str):
    """
    ./deploy/game_environment_migrations.py remove-duplicates s3://ember-prod-prod-phxlabs-telemetry/events-partitioned-by-ingest-timestamp/character_customized/v2023-04-24_19-35-11.436392/day=2023-09-09/hour=21/migrated-from-old-firehose.jsonl.gz

    :param s3_path:
    :return:
    """
    import smart_open
    import json
    import os

    url = urlparse(s3_path)
    prefix = url.path[1:]
    output_path = f"tmp/remove_duplicates/{prefix}"
    subprocess_run(f"mkdir -p {os.path.dirname(output_path)}", print_fn=no_print_fn)

    if os.path.exists(output_path):
        print(f"File {output_path} already exists, skipping")
        return

    print(f"Writing to {output_path}")

    event_ids = set()
    with smart_open.open(
            f"file://{output_path}",
            "wb",
            compression=".gz",
            # pass parameters to the s3 transport layer
            # transport_params={"min_part_size": MIN_MIN_PART_SIZE * 2},
    ) as local_file:
        with smart_open.open(s3_path, "rb") as f:
            for i, line in enumerate(f):
                print(f"\r{i}", end="", file=sys.stderr)
                event_id = json.loads(line.decode("utf-8").rstrip())["event_id"]
                if event_id in event_ids:
                    print(f"Duplicate event_id: {event_id}")
                else:
                    local_file.write(line)
                    event_ids.add(event_id)

    # write file to s3
    subprocess_run(f"aws s3 cp {output_path} {s3_path}")


@group.command()
@click.argument("layer-name-pattern")
@click.option("--dry-run", type=bool, default=False)
def delete_all_lambda_layers(layer_name_pattern: str, dry_run: bool):
    """
    ./deploy/game_environment_migrations.py delete-all-lambda-layers
    :return:
    """
    f"""aws lambda list-layers --query 'Layers[].LayerName'"""
    client = boto3.client("lambda", region_name=os.environ["ENVIRONMENT_REGION"])
    layers = [
        layer["LayerName"]
        for layer in client.list_layers()["Layers"]
        if fnmatch.fnmatch(layer["LayerName"], layer_name_pattern)
    ]

    for layer in layers:
        for version in client.list_layer_versions(LayerName=layer)["LayerVersions"]:
            click.echo(f"Deleting layer {layer} version {version['Version']}")
            if not dry_run:
                client.delete_layer_version(
                    LayerName=layer, VersionNumber=version["Version"]
                )


@group.command()
@click.argument("database")
@click.argument("table")
def delete_partitions(database, table):
    """
    for table in (aws glue get-tables --database-name "$ENVIRONMENT_NAME"_telemetry | jq -r '.TableList[].Name')
       echo $table
       ./deploy/game_environment_migrations.py delete-partitions $GLUE_DATABASE_NAME $table
    end

    :param database:
    :param table:
    :return:
    """
    batch = 25
    glue_client = boto3.client(
        "glue", config=Config(region_name=os.environ["AWS_REGION"])
    )

    paginator = glue_client.get_paginator('get_partitions')
    partitions = [partition for page in list(paginator.paginate(
        DatabaseName=database,
        TableName=table,
        PaginationConfig={
            "PageSize": 1000,
            # 'MaxItems': 10,
            "StartingToken": None
        },
    )) for partition in page["Partitions"]]

    click.echo(f"Found {len(partitions)} partitions for table {table}")

    for i in range(0, len(partitions), batch):
        to_delete = [{k: v[k]} for k, v in zip(["Values"] * batch, partitions[i:i + batch])]
        click.echo(f"Deleting {len(to_delete)} partitions for table {table} (from {i} to {i + batch})")
        glue_client.batch_delete_partition(
            DatabaseName=database,
            TableName=table,
            PartitionsToDelete=to_delete
        )



#
# ```

@group.command()
@click.argument(
    "partition_file_path",
    type=click.File('r'),
)
def create_partitions(partition_file_path):
    """
    Compute partition paths

    First, check that events only have a single version (otherwise you'll need to run this command for each version)
    for table in (aws glue get-tables --database-name "$ENVIRONMENT_NAME"_telemetry | jq -r '.TableList[].Name')
      echo $table
      aws s3 ls s3://$BUCKET_NAME/events-partitioned/$table/
    end

    aws s3 ls --human-readable --rec $BUCKET_NAME/events-partitioned-by-ingest-timestamp/ | tr -s ' ' | cut -d ' ' -f 5  | xargs -P 30 -I {} dirname {} | sort | uniq > tmp/partitions

    ./deploy/game_environment_migrations.py create-partitions tmp/partitions

    :param partition_file_path:
    :return:
    """
    database_name = os.environ["GLUE_DATABASE_NAME"]
    partitions_by_table = get_partitions_by_table(partition_file_path)

    glue_client = boto3.client(
        "glue", config=Config(region_name=os.environ["AWS_REGION"])
    )

    for table_name, partition_paths in partitions_by_table.items():
        create_partitions_for_table(
            glue_client, database_name, table_name, partition_paths
        )
        click.echo(f"Created partitions for table {table_name}: {len(partition_paths)}")


def create_partitions_for_table(
    glue_client, database_name: str, table_name: str, partition_paths: List[str]
):
    batch = 100

    for i in range(0, len(partition_paths), batch):
        glue_client.batch_create_partition(
            DatabaseName=database_name,
            TableName=table_name,
            PartitionInputList=[
                get_partition_input(partition_path, os.environ["BUCKET_NAME"])
                for partition_path in partition_paths[i:i + batch]
            ],
        )


def get_partition_input(partition_path: str, bucket_name: str) -> str:
    return {
        "Values": get_partition_values(partition_path),
        "StorageDescriptor": {
            # s3://ember-prod-cert-phxlabs-telemetry/events-partitioned/ping/v2023-01-13_20-44-18.228275/day=2023-04-26/hour=19/
            "Location": f"s3://{bucket_name.lstrip('/').rstrip('/')}/{partition_path.lstrip('/').rstrip('/')}/",
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {
                "SerializationLibrary": "org.openx.data.jsonserde.JsonSerDe"
            },
        },
    }


def get_partition_values(partition_path: str) -> List[str]:
    pattern = f".+/day=(?P<day>\\d{{4}}-\\d{{2}}-\\d{{2}})/hour=(?P<hour>\\d{{2}})"
    m = re.match(pattern, partition_path)

    return [m.group("day"), m.group("hour")]


def get_partitions_by_table(partition_file_path):
    partitions_by_table = defaultdict(list)

    with partition_file_path as f:
        for index, partition_path in enumerate(f):
            # events-partitioned-by-ingest-timestamp/character_customized/v2023-04-24_19-35-11.436392/day=2023-09-15/hour=02
            partition_path = partition_path.rstrip("\n")
            # print(f"aws glue create-partition --database-name telemetry --table-name events --partition-input 'Values={partition_path}'")
            table_name = partition_path.split("/")[1]
            partitions_by_table[table_name].append(partition_path)

    for partition_paths in partitions_by_table.values():
        partition_paths.sort(reverse=True)

    return partitions_by_table


if __name__ == "__main__":
    group()
