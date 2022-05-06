from typing import Type, Dict, List

from fastapi import APIRouter, HTTPException, Body
from api.models import (
    MetaModel,
    deserialize_api_model,
    serialize_api_model,
    deserialize_store_model,
    serialize_store_model,
    TelemetryModel,
)
from api.model_store import store
from pydantic import parse_obj_as
import boto3
from botocore.exceptions import ClientError
import os
import logging
from jsf import JSF
from botocore.config import Config
from api.logging_config import *
from starlette.status import HTTP_404_NOT_FOUND
from aws_xray_sdk.core import patch


libs_to_patch = ("boto3",)
# patch(libs_to_patch)


router = APIRouter()


GLUE_DATABASE_NAME = os.environ.get("GLUE_DATABASE_NAME")
FIREHOSE_OUTPUT_PATH = os.environ.get("FIREHOSE_OUTPUT_PATH")
logger = logging.getLogger("models")


PYDANTIC_TO_GLUE_TYPES_MAPPING = {
    "string": "string",
    "timestamp": "timestamp",
    "float": "float",
    "number": "float",
    "integer": "int",
    "boolean": "bool",
    "array": "array",
}


REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")


config = Config(region_name=REGION, retries={"max_attempts": 3, "mode": "standard"})


def glue_column(name, _type):
    return {"Name": name, "Type": _type}


@router.get("/model", status_code=200)
def get_model_list():
    logger.debug("Fetching models from store")
    return [serialize_api_model(deserialize_store_model(m)) for m in store.get_models()]


@router.get("/model/{model_title}", status_code=200)
def get_model(model_title: str):
    for model in store.get_models():
        if model["title"] == model_title:
            return serialize_api_model(deserialize_store_model(model))

    raise HTTPException(status_code=HTTP_404_NOT_FOUND)


@router.post("/model", status_code=201)
# TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
# Using json body allows us to make the difference between a value that
# was explicitly given with None and an omitted value (Pydantic does not),
# for default values (no default value => mandatory field)
async def save_model(body=Body(...)):
    logger.debug(body)

    # validate json payload
    parse_obj_as(MetaModel, body)

    try:
        PydanticModel = deserialize_api_model(body)
        # MetaModel is only used to validate input, then we create a model from json we get
        store.save_model(PydanticModel)
    except Exception as e:
        logger.warning("Could not save model in store: %s", e)
        raise e

    try:
        # create model in glue store
        logger.debug("Creating table in glue for model %s", body)
        schema = PydanticModel.schema()
        table_name = schema["properties"]["event_name"]["default"]
        response = create_or_update_glue_table(
            GLUE_DATABASE_NAME,
            table_name,
            f"{FIREHOSE_OUTPUT_PATH}{table_name}/",
            schema,
        )
        logger.debug("Glue table saved %s", response)
    except ClientError as e:
        raise HTTPException(status_code=503, detail=f"Unknown exception {e}")
    except Exception as e:
        logger.warning(f"error: {e}")
        raise e
    else:
        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            logger.error(
                "Could not create glue table %s in database %s: %s",
                table_name,
                GLUE_DATABASE_NAME,
                response,
            )
            raise HTTPException(
                status_code=503,
                detail=f"Could not create glue table {table_name} in database {GLUE_DATABASE_NAME}: {response}",
            )

    return {
        "model_registered": serialize_api_model(PydanticModel),
        "testing_events": generate_testing_events(PydanticModel, 4),
        "link_to_unreal_plugin_auto_generated_code": "TODO",
    }


@router.get("/model/example/{model_title}", status_code=200)
async def get_model_example_event(model_title: str, n: int = 1):
    for model in store.get_models():
        if model["title"] == model_title:
            return generate_testing_events(deserialize_store_model(model), n)

    raise HTTPException(status_code=HTTP_404_NOT_FOUND)


def generate_testing_events(model: Type[TelemetryModel], number_of_events: int) -> List[Dict]:
    store_model = serialize_store_model(model)
    testing_events = JSF(store_model).generate(number_of_events)
    testing_events = [testing_events] if number_of_events == 1 else testing_events

    for testing_event in testing_events:
        testing_event["event_name"] = store_model["title"]

    return testing_events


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


def to_glue_columns(pydantic_schema):
    columns = []

    for field_name, props in pydantic_schema["properties"].items():
        column_type = PYDANTIC_TO_GLUE_TYPES_MAPPING[props["type"]]

        if column_type == "array":
            items_type = PYDANTIC_TO_GLUE_TYPES_MAPPING[props["items"]["type"]]
            column_type = f"{column_type}<{items_type}>"

        columns.append(glue_column(field_name, column_type))

    return columns


def create_or_update_glue_table(database_name, table_name, s3_path, pydantic_schema):
    client = boto3.client("glue", config=config)
    columns = to_glue_columns(pydantic_schema)
    logger.debug("Pydantic schema mapped to glue columns: %s", columns)

    table_input = {
        "Name": table_name,
        "Description": pydantic_schema["title"],
        "Owner": "PHX Insights",
        "StorageDescriptor": {
            "Columns": columns,
            "Location": s3_path,
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "Compressed": False,
            "SerdeInfo": {"SerializationLibrary": "org.openx.data.jsonserde.JsonSerDe"},
        },
        "TableType": "EXTERNAL_TABLE",
        # partitioning, see https://docs.aws.amazon.com/athena/latest/ug/partition-projection-kinesis-firehose-example.html
        "Parameters": {
            "projection.enabled": "true",
            # 'storage.location.template': f'{s3_path}${{year}}/${{month}}/${{day}}/${{hour}}/',
            "storage.location.template": f"{s3_path}${{year}}/${{month}}/${{day}}/",
            "projection.year.type": "integer",
            "projection.year.range": "2022,2024",
            "projection.year.digits": "4",
            "projection.month.type": "integer",
            "projection.month.range": "01,12",
            "projection.month.digits": "2",
            "projection.day.type": "integer",
            "projection.day.range": "01,31",
            "projection.day.digits": "2",
            # 'projection.hour.type': 'integer',
            # 'projection.hour.range': '0,23',
            # 'projection.hour.digits': '2',
        },
        "PartitionKeys": [
            glue_column(column_name, "int") for column_name in ("year", "month", "day")
        ]
        # 'PartitionKeys': [glue_column(column_name, 'int') for column_name in ('year', 'month', 'day', 'hour')]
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
