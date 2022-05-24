import json
from typing import Type, Dict, List, Set
from fastapi import APIRouter, HTTPException, Body
from starlette.requests import Request

from api.glue import create_or_update_glue_table, delete_glue_table
from api.models import (
    MetaModel,
    deserialize_api_model,
    serialize_api_model,
    deserialize_store_model,
    serialize_store_model,
    TelemetryModel, ModelDifference, ModelNotBackwardCompatibleError,
)
from datetime import datetime, timezone
from api.model_store import store, ModelNotFoundError
from pydantic import parse_obj_as
import os
import logging
from botocore.exceptions import ClientError
from jsf import JSF
from api.logging_config import *
from starlette.status import HTTP_404_NOT_FOUND, HTTP_422_UNPROCESSABLE_ENTITY


router = APIRouter()


GLUE_DATABASE_NAME = os.environ.get("GLUE_DATABASE_NAME")
FIREHOSE_OUTPUT_PATH = os.environ.get("FIREHOSE_OUTPUT_PATH")
logger = logging.getLogger("models")


@router.get("/model", status_code=200)
def get_model_list():
    """
    Get the list of all models
    :return:
    """
    logger.debug("Fetching models from store")
    return [deserialize_store_model(m).__name__ for m, _ in store.get_models()]


@router.get("/model/{model_title}", status_code=200)
def get_model(model_title: str):
    """
    Get a model definition
    :param model_title:
    :return:
    """
    try:
        raw_model, _ = store.get_model(model_title)
        return serialize_api_model(deserialize_store_model(raw_model))
    except ModelNotFoundError:
        raise HTTPException(status_code=HTTP_404_NOT_FOUND)


@router.delete("/model/{model_title}")
def delete_model(model_title: str):
    """
    Remove an event type ("events" API will then reject related events). Also removes the table in Athena (even though data is no longer accessible through Athena, it's not deleted)
    :param model_title:
    :return:
    """
    try:
        raw_model, _ = store.delete_model(model_title)
        model = serialize_api_model(deserialize_store_model(raw_model))
        response = delete_glue_table(GLUE_DATABASE_NAME, table_name=model_title)
    except ModelNotFoundError:
        raise HTTPException(status_code=HTTP_404_NOT_FOUND)
    else:
        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            logger.error(
                "Could not delete glue table %s in database %s: %s",
                model_title,
                GLUE_DATABASE_NAME,
                response,
            )
            raise HTTPException(
                status_code=503,
                detail=f"Could not delete glue table {model_title} in database {GLUE_DATABASE_NAME}: {response}",
            )

        return model


@router.post("/model", status_code=201)
# TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
async def save_model(model: MetaModel, request: Request):
    """
    Create a new type of event, thus making the "events" endpoint ready to accept new events.
    :param model: model definition
    :param request:
    :return: newly defined event type
    """
    # json parsing is not supposed to fail as validation has already succeeded
    # Using json body allows us to make the difference between a value that
    # was explicitly given with None and an omitted value (Pydantic does not),
    # for default values (no default value => mandatory field)
    body = json.loads((await request.body()).decode('utf-8'))
    logger.debug(body)

    pydantic_model = deserialize_api_model(body)

    try:
        existing_model, existing_s3_path = verify_model_is_backward_compatible(pydantic_model)
    except ModelNotBackwardCompatibleError as e:
        raise HTTPException(
            status_code=HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Model contains changes that are not backward compatible (changing field type, making an optional "
                   f"field mandatory, removing/renaming a field, or adding a mandatory field): {e.diff}. To force "
                   f"breaking changes in model definition, please delete the model and re-create it (existing data"
                   f" will be hidden but not lost)"
        )

    schema = serialize_api_model(pydantic_model, delete_parent_properties=False)
    table_name = schema["event_name"]
    version = f"v{datetime.now(timezone.utc).strftime('%Y-%m-%d_%H-%M-%S')}"
    s3_path = f"{FIREHOSE_OUTPUT_PATH}{table_name}/{version}/" \
        if existing_model is None else existing_s3_path

    try:
        # MetaModel is only used to validate input, then we create a model from json we get
        store.save_model(pydantic_model, s3_path)
    except Exception as e:
        logger.warning("Could not save model in store: %s", e)
        raise e

    try:
        logger.debug("Creating or updating table in glue for model %s", body)
        response = create_or_update_glue_table(
            GLUE_DATABASE_NAME,
            table_name,
            s3_path,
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
        "model_registered": serialize_api_model(pydantic_model),
        "testing_events": generate_testing_events(pydantic_model, 4),
        # "link_to_unreal_plugin_auto_generated_code": "TODO",
    }


@router.get("/model/example/{model_title}", status_code=200)
async def get_model_example_event(model_title: str, n: int = 1):
    """
    Get examples of events you can simply copy paste and send to "events" endpoint
    :param model_title:
    :param n:
    :return:
    """
    for model, _ in store.get_models():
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


def verify_model_is_backward_compatible(new_model: Type[TelemetryModel]) -> bool:
    try:
        raw_model, s3_path = store.get_model(new_model.__name__)
        old_model = deserialize_store_model(raw_model)
    except ModelNotFoundError:
        logger.debug('Model %s does not exist yet', new_model.__name__)
        old_model = None

    if old_model is None:
        logger.debug('No model exist for %s yet', new_model.__name__)
        return None, None

    diff = ModelDifference(old_model, new_model)
    logger.debug('Diff between models %s', diff)

    if not diff.is_backward_compatible:
        raise ModelNotBackwardCompatibleError(diff)

    return old_model, s3_path
