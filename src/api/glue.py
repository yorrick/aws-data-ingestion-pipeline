from typing import Dict, List

from botocore.exceptions import ClientError
import boto3
from botocore.config import Config
import os
import logging

from api.constants import FLOAT_DECIMAL_PLACES

REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")

config = Config(region_name=REGION, retries={"max_attempts": 3, "mode": "standard"})
logger = logging.getLogger("models")


PYDANTIC_TO_GLUE_TYPES_MAPPING = {
    "string": "string",
    "timestamp": "timestamp",
    "float": f"decimal({FLOAT_DECIMAL_PLACES},{FLOAT_DECIMAL_PLACES})",
    "integer": "bigint",
    "boolean": "boolean",
    "array": "array",
}


IGNORED_COLUMNS = ("event_name",)


def table_exists(client, database_name, table_name):
    try:
        client.get_table(DatabaseName=database_name, Name=table_name)
    except ClientError as e:
        if e.response["Error"]["Code"] == "EntityNotFoundException":
            return False
        else:
            raise e
    else:
        return True


def to_glue_columns(pydantic_schema: Dict) -> List:
    columns = []

    for field_name, props in pydantic_schema["fields"].items():
        if field_name in IGNORED_COLUMNS:
            continue

        column_type = PYDANTIC_TO_GLUE_TYPES_MAPPING[props["type"]]

        if column_type == "array":
            items_type = PYDANTIC_TO_GLUE_TYPES_MAPPING[props["items"]["type"]]
            column_type = f"{column_type}<{items_type}>"

        columns.append(glue_column(field_name, column_type, props.get("description")))

    # columns.append(glue_column("version", "string", "Event type version"))
    columns.append(
        glue_column(
            "ingest_timestamp",
            "timestamp",
            "UTC timestamp of the moment the events was "
            "successfully received by ingestion API",
        )
    )

    return columns


def delete_glue_table(database_name: str, table_name: str) -> Dict:
    client = boto3.client("glue", config=config)
    return client.delete_table(DatabaseName=database_name, Name=table_name)


def create_or_update_glue_table(
    database_name: str, table_name: str, s3_path: str, pydantic_schema: Dict
) -> Dict:
    client = boto3.client("glue", config=config)
    columns = to_glue_columns(pydantic_schema)

    logger.debug("Pydantic schema mapped to glue columns: %s", columns)

    table_input = {
        "Name": table_name,
        "Description": pydantic_schema.get("description", ""),
        "Owner": "PHX Insights",
        "StorageDescriptor": {
            "Columns": columns,
            "Location": s3_path,
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {"SerializationLibrary": "org.openx.data.jsonserde.JsonSerDe"},
        },
        "TableType": "EXTERNAL_TABLE",
        # partitioning, see https://docs.aws.amazon.com/athena/latest/ug/partition-projection-kinesis-firehose-example.html
        "Parameters": {
            "projection.enabled": "true",
            "storage.location.template": f"{s3_path}day=${{day}}/hour=${{hour}}/",
            # https://docs.aws.amazon.com/athena/latest/ug/partition-projection-supported-types.html
            "projection.day.type": "date",
            "projection.day.format": "yyyy-MM-dd",
            "projection.day.range": "NOW-3MONTHS,NOW",
            "projection.columnName.interval": str(1),
            "projection.columnName.interval.unit": "DAYS",
            "projection.hour.type": "integer",
            "projection.hour.range": "0,23",
            "projection.hour.digits": "2",
        },
        "PartitionKeys": [
            glue_column("day", "string", "Date partition key"),
            # partitions do not use integer for type, but int
            glue_column("hour", "int", "Hour partition key"),
        ],
    }

    if table_exists(client, database_name, table_name):
        response = client.update_table(
            DatabaseName=database_name, TableInput=table_input
        )
    else:
        response = client.create_table(
            DatabaseName=database_name, TableInput=table_input
        )

    return response


def glue_column(name: str, _type: str, comment: str) -> Dict:
    comment = "" if comment is None else comment
    return {"Name": name, "Type": _type, "Comment": comment}
