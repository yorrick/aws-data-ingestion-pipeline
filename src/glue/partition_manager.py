import os
import re
from collections import defaultdict
from typing import List, Set, Tuple, Dict

import boto3
from botocore.config import Config


REGION = os.environ["AWS_REGION"]
GLUE_DATABASE_NAME = os.environ["GLUE_DATABASE_NAME"]
GLUE_CLIENT = boto3.client(
    "glue", config=Config(region_name=os.environ["AWS_REGION"])
)
EVENTS_PARTITIONED_PREFIX = os.environ["EVENTS_PARTITIONED_PREFIX"]


def handler(event, context):
    potential_table_partitions = get_potential_table_partitions(event)
    partitions_to_create = {table_name: get_partitions_to_create(GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths)
                            for table_name, partition_paths in potential_table_partitions.items()}

    for table_name, partition_paths in partitions_to_create.items():
        create_partitions_for_table(GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths)


def get_potential_table_partitions(event) -> Dict[str, Set[str]]:
    potential_table_partitions = defaultdict(set)
    for s3_event in event["Records"]:
        bucket = s3_event["s3"]["bucket"]["name"]
        key = s3_event["s3"]["object"]["key"]
        partition_path = get_partition_path(bucket, key, EVENTS_PARTITIONED_PREFIX)
        if partition_path is not None:
            potential_table_partitions[get_table_name(key)].add(partition_path)

    return potential_table_partitions


def get_partitions_to_create(glue_client, database_name: str, table_name: str, potential_partition_paths: Set[str]) -> List[str]:
    """
    Returns the list of tables that need to be created or updated
    """
    partitions_to_get = [{"Values": get_partition_values(pp)} for pp in potential_partition_paths]

    existing_partitions = {p["StorageDescriptor"]["Location"] for p in glue_client.batch_get_partition(
        DatabaseName=database_name,
        TableName=table_name,
        PartitionsToGet=partitions_to_get
    )["Partitions"]}

    return sorted(list(potential_partition_paths - existing_partitions))


def create_partitions_for_table(glue_client, database_name: str, table_name: str, partition_paths: List[List[str]]):
    schema = glue_client.get_table(DatabaseName=database_name, Name=table_name)["Table"]["StorageDescriptor"]
    response = glue_client.batch_create_partition(
        DatabaseName=database_name,
        TableName=table_name,
        PartitionInputList=[get_partition_input(partition_path, schema) for partition_path in partition_paths]
    )

    if response.get("Errors", []):
        raise Exception(
            f"Failed to create partitions for table {table_name} and paths {partition_paths}: {response['Errors']}")
    return response


def get_partition_input(partition_path: str, schema) -> str:
    return {
        'Values': get_partition_values(partition_path),
        'StorageDescriptor': {
            'Location': partition_path,
            'InputFormat': schema['InputFormat'],
            'OutputFormat': schema['OutputFormat'],
            'SerdeInfo': schema['SerdeInfo']
        }
    }


def get_partition_values(partition_path: str) -> List[str]:
    pattern = f".+/day=(?P<day>\\d{{4}}-\\d{{2}}-\\d{{2}})/hour=(?P<hour>\\d{{2}})/"
    m = re.match(pattern, partition_path)

    return [m.group("day"), m.group("hour")]


def get_table_name(s3_key) -> str:
    """
    Extracts the event name and version from the S3 key
    """
    return s3_key.split("/")[1]


def get_partition_path(bucket, s3_key, events_partitioned_prefix) -> str:
    """
    Extracts the Glue partition path from the S3 key
    """
    pattern = f"(?P<partitionpath>{events_partitioned_prefix.rstrip('/')}/.+/day=\\d{{4}}-\\d{{2}}-\\d{{2}}/hour=\\d{{2}}/)(?P<filename>.+)"

    if m := re.match(pattern, s3_key):
        return f"s3://{bucket}/{m.group('partitionpath')}"
    else:
        return None


if __name__ == "__main__":
    event = {
        "Records": [
            {
                "s3": {
                    "bucket": {
                        "name": "insights-dev-dev-phxlabs-telemetry"
                    },
                    "object": {
                        "key": "events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/dev-telemetry-4-2022-10-17-13-00-38-9d495f9a-84b3-3d4b-a021-d8378ff4914e.gz"
                    }
                }
            }
        ]
    }

    handler(event, None)
