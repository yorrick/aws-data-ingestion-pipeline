import os
from data_compactor.logging_config import configure_logging
configure_logging(os.environ.get("LOGGING_LEVEL", "WARNING"))
import logging
import json
from functools import partial
from typing import List, Iterable
from os.path import basename
import boto3
from datetime import datetime
import smart_open
from smart_open.s3 import MIN_MIN_PART_SIZE
from botocore.config import Config


config = Config(
   retries = {
      'max_attempts': 10,
      'mode': 'adaptive'
   }
)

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
    print(os.environ["LOGGING_LEVEL"])
    print(logger.level)
    logging.INFO
    logger.error("Test error")
    logger.warning("Test warning")
    logger.info("Test info")
    logger.debug("Test debug")

    logger.debug("Received event: %s", event)

    s3_prefix = (
        json.loads(event["Records"][0]["body"])["prefix"].lstrip("/").rstrip("/")
    )
    utc_current_timestamp = datetime.utcnow().strftime("%Y-%m-%d_%H-%M-%S")
    s3_objects = list_s3_objects(os.environ["BUCKET_NAME"], s3_prefix, select_predicate=is_not_compaction_result)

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

        compacted_file_name = f"{COMPACTED_PREFIX}{index}_{utc_current_timestamp}.gz"
        output_path = f"s3://{BUCKET_NAME}/{s3_prefix}/{compacted_file_name}"
        # TODO remove this line
        output_path = output_path.replace(
            "events-partitioned/", "events-partitioned-compacted/", 1
        )

        logger.info(
            f"Batch {index} ({sum([f.size for f in batch])} bytes) => {output_path}"
        )
        # TODO generate a manifest file so we can know which files were compacted (check what types of files are ignore by Athena)
        logger.debug("\n".join([f"{f.size} {f.key}" for f in batch]))

        # TODO uncomment this line
        # compact_objects(output_path, batch)


def is_not_compaction_result(s3_object):
    return not basename(s3_object.key).startswith(COMPACTED_PREFIX)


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

        for index, key in enumerate(s3_objects):
            with smart_open.open(f"s3://{BUCKET_NAME}/{key}", mode="rb", transport_params={
                "client": s3_client,
            }) as events:
                for event in events:
                    compacted_file.write(event)
                    lines += 1

    logger.info("Compacted %s lines to %s", lines, output_path)


def is_current_batch_complete(max_file_size_in_kb, current_batch, current_element):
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
