import os
from data_compactor.logging_config import configure_logging

configure_logging(os.environ.get("LOGGING_LEVEL", "WARNING"))
import logging
import json
from urllib.parse import urlparse
from functools import partial
from typing import List, Iterable
from os.path import basename, dirname
import boto3
from datetime import datetime
import smart_open
from smart_open.s3 import MIN_MIN_PART_SIZE
from botocore.config import Config


config = Config(retries={"max_attempts": 10, "mode": "adaptive"})

s3_client = boto3.client("s3", config=config)


logger = logging.getLogger("data_compactor")
BUCKET_NAME = os.environ["BUCKET_NAME"]
MAX_FILE_SIZE_IN_KB = int(os.environ.get("MAX_FILE_SIZE_IN_KB", 50 * 1024))
COMPACTED_PREFIX = "compacted_"


def lambda_handler(event, context):
    """
    Compacts the data from the given S3 prefix into a single file
    Can restart the compaction process if it fails
    Ignores files that were already compacted
    :param event:
    :param context:
    :return:
    """
    logger.info("Received event: %s", event)

    s3_prefix = (
        json.loads(event["Records"][0]["body"])["prefix"].lstrip("/").rstrip("/")
    )
    utc_current_timestamp = datetime.utcnow().strftime("%Y-%m-%d_%H-%M-%S")

    already_compacted_objects = get_already_compacted_objects(get_target_path(s3_prefix))
    # TODO DONE already_compacted_objects have no effect!!! check this with aws logs tail /aws/lambda/$ENVIRONMENT_NAME-data_compactor --filter-pattern '"client_performance/v2023-04-24_19-35-14.775867/day=2023-09-13/hour=20"' --since 15m --follow
    # TODO compaction is triggered every 5 minutes because it's the deduplication interval that defines this BUT I SEEM TO REMEMBER THAT IT WAS TRIGGERED EVERY 15 MINUTES BEFORE, WHY?
    # TODO if this is the case, we could maybe consume messages in batches
    logger.debug(
        "Already compacted objects under %s",
        get_target_path(s3_prefix),
        extra={"already_compacted_objects": sorted(list(already_compacted_objects))},
    )

    s3_objects = list_s3_objects(
        BUCKET_NAME,
        f"{s3_prefix}/",
        select_predicate=partial(
            is_not_compaction_result,
            already_compacted_objects=already_compacted_objects,
        ),
    )

    for index, batch in enumerate(
        generate_batches(
            s3_objects,
            partial(is_current_batch_complete, max_file_size_in_kb=MAX_FILE_SIZE_IN_KB),
        )
    ):
        if len(batch) == 1:
            logger.info(
                f"Batch {index} contains a single object ({batch[0].key}), ignoring"
            )
            continue

        compacted_file_name = (
            f"{COMPACTED_PREFIX}{index:03d}_{utc_current_timestamp}.gz"
        )
        output_path = f"s3://{BUCKET_NAME}/{s3_prefix}/{compacted_file_name}"
        output_path = get_target_path(output_path)

        logger.info(
            f"Batch {index} ({len(batch)} files, {sum([f.size for f in batch])} bytes) => {output_path}"
        )

        source_files = sorted([o.key for o in batch])
        logger.debug("Source object list", extra={"source_files": source_files})
        # create metadata file
        compact_objects(output_path, batch)
        create_batch_metadata_file(output_path, source_files)


# TODO remove this function
def get_target_path(path: str) -> str:
    return path.replace(
        "events-partitioned/", "events-partitioned-compacted/", 1
    )


def get_already_compacted_objects(s3_prefix: str):
    existing_metadata_files = list_s3_objects(
        BUCKET_NAME,
        f"{s3_prefix}/.",
    )

    result = set()

    for s3_object in existing_metadata_files:
        with smart_open.open(
            f"s3://{BUCKET_NAME}/{s3_object.key}",
            mode="rb",
            transport_params={
                "client": s3_client,
            },
        ) as metadata_file:
            compacted_object_list = json.load(metadata_file)
            result.update(compacted_object_list)

    return result


def create_batch_metadata_file(output_path: str, source_files: List[str]):
    url = urlparse(output_path)
    path = url.path.lstrip("/").rstrip("/")
    compacted_file_name = basename(path).replace(".gz", ".json")
    compacted_file_path = dirname(path)
    metadata_file_path = f"{compacted_file_path}/.{compacted_file_name}"
    bucket_name = url.netloc

    logger.info("Creating metadata file s3://%s/%s", bucket_name, metadata_file_path)

    response = s3_client.put_object(
        Body=json.dumps(source_files).encode("utf-8"),
        Bucket=bucket_name,
        Key=metadata_file_path,
    )
    logger.debug("Metadata file created: %s", response)


def is_not_compaction_result(s3_object, already_compacted_objects):
    return (
        not basename(s3_object.key).startswith(COMPACTED_PREFIX)
        and s3_object.key not in already_compacted_objects
    )


def compact_objects(output_path: str, s3_objects: List[object]):
    """
    Compacts the given S3 objects into a single file
    """
    with smart_open.open(
        output_path,
        "wb",
        compression=".gz",
        # pass parameters to the s3 transport layer
        transport_params={"min_part_size": MIN_MIN_PART_SIZE * 2},
    ) as compacted_file:
        lines = 0

        for index, s3_object in enumerate(s3_objects):
            with smart_open.open(
                f"s3://{BUCKET_NAME}/{s3_object.key}",
                mode="rb",
                transport_params={
                    "client": s3_client,
                },
            ) as events:
                for event in events:
                    compacted_file.write(event)
                    lines += 1

    logger.info("Compacted %s lines to %s", lines, output_path)


def is_current_batch_complete(current_batch, current_element, max_file_size_in_kb):
    return (
        sum([o.size for o in current_batch]) + current_element.size
    ) > max_file_size_in_kb * 1024


def generate_batches(iterable, yield_batch_predicate: callable) -> Iterable[list]:
    current_batch = []

    for element in iterable:
        if yield_batch_predicate(current_batch, element):
            yield current_batch
            current_batch = []
        current_batch.append(element)

    if current_batch:
        yield current_batch


def list_s3_objects(bucket_name, prefix, select_predicate=lambda x: True):
    """
    Lists all objects in the given bucket and prefix, sorted (List results are always returned in UTF-8 binary order)
    (https://docs.aws.amazon.com/AmazonS3/latest/userguide/ListingKeysUsingAPIs.html)
    :param bucket_name:
    :param prefix:
    :param select_predicate:
    :return:
    """
    s3 = boto3.resource("s3", config=config)
    bucket = s3.Bucket(bucket_name)

    for obj in bucket.objects.filter(Prefix=prefix, Delimiter="/", MaxKeys=10):
        if select_predicate(obj):
            yield obj
