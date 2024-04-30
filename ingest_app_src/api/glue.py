from typing import Dict, List
from botocore.exceptions import ClientError
import boto3
from botocore.config import Config
import os
from api.logging_config import get_ingest_app_logger
from api.models import HTTP_HEADER_CLIENT_IP_TYPE, HTTP_HEADER_CLIENT_COUNTRY_TYPE

REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")

config = Config(region_name=REGION, retries={"max_attempts": 3, "mode": "standard"})
logger = get_ingest_app_logger()


SIMPLE_TYPES_MAPPING = {
    "string": "string",
    "timestamp": "timestamp",
    "float": "double",
    "integer": "bigint",
    "boolean": "boolean",
    HTTP_HEADER_CLIENT_IP_TYPE: "string",
    HTTP_HEADER_CLIENT_COUNTRY_TYPE: "string",
}


PYDANTIC_TO_GLUE_TYPES_MAPPING = SIMPLE_TYPES_MAPPING | {
    f"array<{pydantic_type}>": f"array<{glue_type}>"
    for pydantic_type, glue_type in SIMPLE_TYPES_MAPPING.items()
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

    columns.append(
        glue_column(
            "extra_fields",
            "string",
            "Additional fields that are not part of the schema when model validation allows it",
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
        "Parameters": {},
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
