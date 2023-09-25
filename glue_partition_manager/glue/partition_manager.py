import json
import re
from collections import defaultdict
from typing import List, Set, Dict
from urllib.parse import unquote
from glue.logging_config import *


logger = logging.getLogger("partition_manager")


def get_potential_table_partitions(event, prefix) -> Dict[str, Set[str]]:
    """
    Extracts the potential partitions for each S3 event
    """
    potential_table_partitions = defaultdict(set)
    for s3_event in get_embedded_s3_records(event):
        bucket, key = get_bucket_and_key_from_record(s3_event)
        partition_path = get_partition_path(bucket, key, prefix)
        if partition_path is not None:
            potential_table_partitions[get_table_name(key)].add(partition_path)

    return potential_table_partitions


def get_embedded_s3_records(event):
    """
    Extracts the embedded S3 records from the event
    """
    for record in event["Records"]:
        body = json.loads(record["body"])
        if "Records" not in body:
            logger.info("Could not find records in body %s", body)
        yield from body.get("Records", [])


def get_bucket_and_key_from_record(record):
    return record["s3"]["bucket"]["name"], unquote(record["s3"]["object"]["key"])


def get_partitions_to_create(
    glue_client,
    database_name: str,
    table_name: str,
    potential_partition_paths: Set[str],
) -> List[str]:
    """
    Returns the list of tables that need to be created or updated
    """
    table_location = glue_client.get_table(DatabaseName=database_name, Name=table_name)[
        "Table"
    ]["StorageDescriptor"]["Location"]
    logger.info("Table location: %s", table_location)
    logger.info("Potential partitions: %s", potential_partition_paths)

    # partitions_to_get = [
    #     {"Values": get_partition_values(pp)} for pp in potential_partition_paths
    # ]

    # FIXME? is it efficient to get all partitions and then filter them? Why not just try to create all partitions since we ignore AlreadyExistsException already?
    # existing_partitions = get_existing_partitions(
    #     glue_client, database_name, table_name, partitions_to_get
    # )

    # result = list(potential_partition_paths - existing_partitions)
    
    result = list(potential_partition_paths)
    logger.info("Unfiltered partitions to create: %s", result)

    # do not consider potential partitions that are not related to the current version of the table
    filtered_result = sorted(p for p in result if p.startswith(table_location))

    logger.info("Filtered partitions to create: %s", filtered_result)
    return filtered_result


def is_already_exists_exception(error):
    return error["ErrorDetail"]["ErrorCode"] == "AlreadyExistsException"


def get_existing_partitions(
    glue_client, database_name, table_name, all_partitions_to_get
):
    result = []
    for partitions_to_get in disjoint_window(all_partitions_to_get, 1000):
        result.extend(
            {
                p["StorageDescriptor"]["Location"]
                for p in glue_client.batch_get_partition(
                    DatabaseName=database_name,
                    TableName=table_name,
                    PartitionsToGet=partitions_to_get,
                )["Partitions"]
            }
        )
    return set(result)


def disjoint_window(iterable, window_size):
    for i in range(0, len(iterable), window_size):
        yield iterable[i : i + window_size]


def create_partitions_for_table(
    glue_client, database_name: str, table_name: str, partition_paths: List[List[str]]
):
    schema = glue_client.get_table(DatabaseName=database_name, Name=table_name)[
        "Table"
    ]["StorageDescriptor"]

    # we do not handle more than 100 partitions at a time, but this should never happen with S3 => SQS => Lambda integration
    response = glue_client.batch_create_partition(
        DatabaseName=database_name,
        TableName=table_name,
        PartitionInputList=[
            get_partition_input(partition_path, schema)
            for partition_path in partition_paths
        ],
    )

    if any(not is_already_exists_exception(error) for error in response.get("Errors", [])):
        raise Exception(
            f"Failed to create partitions for table {table_name} and paths {partition_paths}: {response['Errors']} "
            f"(AlreadyExistsException is expected and ignored, but other errors are not)"
        )
    return response


def get_partition_input(partition_path: str, schema) -> str:
    return {
        "Values": get_partition_values(partition_path),
        "StorageDescriptor": {
            "Location": partition_path,
            "InputFormat": schema["InputFormat"],
            "OutputFormat": schema["OutputFormat"],
            "SerdeInfo": schema["SerdeInfo"],
        },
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


def is_test_event(event):
    return event.get("Event") == "s3:TestEvent"
