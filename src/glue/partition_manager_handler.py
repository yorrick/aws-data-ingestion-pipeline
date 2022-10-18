import os
import boto3
from botocore.config import Config
from glue.partition_manager import get_potential_table_partitions, get_partitions_to_create, create_partitions_for_table


REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")
GLUE_CLIENT = boto3.client(
    "glue", config=Config(region_name=REGION, retries={"max_attempts": 3, "mode": "standard"})
)
GLUE_DATABASE_NAME = os.environ["GLUE_DATABASE_NAME"]
EVENTS_PARTITIONED_PREFIX = os.environ["EVENTS_PARTITIONED_PREFIX"].rstrip("/") + "/"


def handler(event, context):
    potential_table_partitions = get_potential_table_partitions(event, EVENTS_PARTITIONED_PREFIX)
    partitions_to_create = {table_name: get_partitions_to_create(GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths)
                            for table_name, partition_paths in potential_table_partitions.items()}

    for table_name, partition_paths in partitions_to_create.items():
        create_partitions_for_table(GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths)
