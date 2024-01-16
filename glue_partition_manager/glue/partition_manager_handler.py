import os
import boto3
import logging
from botocore.config import Config
from glue.partition_manager import (
    get_potential_table_partitions,
    get_partitions_to_create,
    create_partitions_for_table,
    is_test_event,
)


logger = logging.getLogger("partition_manager")


REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")
GLUE_CLIENT = boto3.client(
    "glue",
    config=Config(region_name=REGION, retries={"max_attempts": 3, "mode": "standard"}),
)
GLUE_DATABASE_NAME = os.environ["GLUE_DATABASE_NAME"]
EVENTS_PARTITIONED_PREFIX = os.environ["EVENTS_PARTITIONED_PREFIX"].rstrip("/") + "/"


# TODO this could probably be replaced by a Glue crawler with "Ignore the change and don't update the table in the data catalog" that would just update the table's partitions (New partitions are added, but existing partitions are not updated)
# We'd need to validate whether we can use a single crawler for all tables or if we need one crawler per table
def handler(event, context):
    logger.debug("Received event: %s", event)

    if is_test_event(event):
        logger.info("Received test event %s, skipping", event)
        return

    potential_table_partitions = get_potential_table_partitions(
        event, EVENTS_PARTITIONED_PREFIX
    )
    logger.info("potential_table_partitions: %s", potential_table_partitions)

    partitions_to_create = {
        table_name: get_partitions_to_create(
            GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths
        )
        for table_name, partition_paths in potential_table_partitions.items()
    }
    logger.info("partitions_to_create: %s", partitions_to_create)

    for table_name, partition_paths in partitions_to_create.items():
        response = create_partitions_for_table(
            GLUE_CLIENT, GLUE_DATABASE_NAME, table_name, partition_paths
        )
        logger.info(
            "Created partitions for table %s: %s (%s)",
            table_name,
            partition_paths,
            response,
        )
