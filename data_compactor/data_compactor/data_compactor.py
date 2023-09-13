import json
from data_compactor.logging_config import *
from datetime import datetime
import smart_open
from smart_open.s3 import MIN_MIN_PART_SIZE
from smart_open.s3 import _list_bucket


logger = logging.getLogger("data_compactor")
BUCKET_NAME = os.environ["BUCKET_NAME"]


def lambda_handler(event, context):
    logger.debug("Received event: %s", event)

    s3_prefix = json.loads(event["Records"][0]["body"])["prefix"].lstrip("/").rstrip("/")
    utc_current_timestamp = datetime.utcnow().strftime("%Y-%m-%d_%H-%M-%S")
    compacted_file_name = f"compacted_{utc_current_timestamp}.gz"

    output_path = f"s3://{BUCKET_NAME}/{s3_prefix}/{compacted_file_name}"
    # TODO remove this line
    output_path = output_path.replace("events-partitioned/", "events-partitioned-compacted/", 1)
    lines = 0

    logger.info("Compacting data from s3://%s/%s/ to %s", BUCKET_NAME, s3_prefix, output_path)

    # TODO limit the resulting file size by limiting the number of input files, and make multiple batches
    # TODO check what types of files are ignore by Athena
    # TODO generate a manifest file so we can know which files were compacted
    # TODO main goal is to be able to restart the compaction process if it fails
    with smart_open.open(
        output_path,
        "wb",
        compression=".gz",
        # pass parameters to the s3 transport layer
        transport_params={"min_part_size": MIN_MIN_PART_SIZE * 2},
    ) as compacted_file:
        for index, key in enumerate(_list_bucket(
            BUCKET_NAME,
            prefix=s3_prefix,
            accept_key=lambda k: k.endswith(".gz") and not k.endswith(compacted_file_name),
        )):
            with smart_open.open(f"s3://{BUCKET_NAME}/{key}", mode="rb") as events:
                for event in events:
                    compacted_file.write(event)
                    lines += 1

    logger.info("Compacted %s lines from %s to %s", lines, s3_prefix, output_path)
