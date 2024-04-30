import copy
import json
from typing import Type, Dict, List

import boto3
from fastapi import APIRouter, HTTPException
from starlette.requests import Request

from api.config import get_lock_telemetry_models
from api.glue import create_or_update_glue_table, delete_glue_table
from api.models import (
    MetaModel,
    deserialize_api_model,
    serialize_api_model,
    deserialize_store_model,
    serialize_store_model,
    TelemetryModel,
    ModelDifference,
    ModelNotBackwardCompatibleError,
    TIMESTAMP_FORMAT,
    is_timestamp_field,
    is_array_timestamp_field,
    BaseTelemetryModel,
)
from datetime import datetime, timezone
from api.model_store import store, ModelNotFoundError, Model
import os
from botocore.exceptions import ClientError
from jsf import JSF
from api.logging_config import *
from starlette.status import (
    HTTP_404_NOT_FOUND,
    HTTP_422_UNPROCESSABLE_ENTITY,
    HTTP_403_FORBIDDEN,
)

from api.v1.endpoints.boto_clients import get_secrets_manager_client

router = APIRouter()

FIREHOSE_OUTPUT_PATH = os.environ.get("FIREHOSE_OUTPUT_PATH")
logger = get_ingest_app_logger()


@router.get("/model", status_code=200)
def get_model_list():
    """
    Get the list of all models
    :return:
    """
    logger.debug("Fetching models from store")
    return [m.name for m in store.get_models()]


@router.get("/model/{model_title}", status_code=200)
def get_model(model_title: str):
    """
    Get a model definition
    :param model_title:
    :return:
    """
    try:
        raw_model = store.get_model(model_title)
        return serialize_api_model(
            deserialize_store_model(
                raw_model.json_schema,
                data_key=None,
                field_hash_salts={},
                model_validation_allow_extra_fields=False,
            )
        )
    except ModelNotFoundError as e:
        raise HTTPException(
            status_code=HTTP_404_NOT_FOUND,
            detail=f"Could not find model '{e.model_name}'",
        )


@router.delete("/model/{model_title}", status_code=200)
def delete_model(model_title: str, request: Request):
    """
    Remove an event type ("events" API will then reject related events). Also removes the table in Athena (even though data is no longer accessible through Athena, it's not deleted)
    :param request:
    :param model_title:
    :return:
    """
    if get_lock_telemetry_models(request.state.config):
        raise HTTPException(
            status_code=HTTP_403_FORBIDDEN,
            detail=f"Telemetry models are locked, please contact the administrator to unlock them.",
        )

    try:
        raw_model = store.delete_model(model_title)
        model = serialize_api_model(
            deserialize_store_model(
                raw_model.json_schema,
                data_key=None,
                field_hash_salts={},
                model_validation_allow_extra_fields=False,
            )
        )
        response = delete_glue_table(glue_database_name(), table_name=model_title)
    except ModelNotFoundError as e:
        raise HTTPException(
            status_code=HTTP_404_NOT_FOUND,
            detail=f"Could not find model '{e.model_name}'",
        )
    else:
        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            logger.error(
                "Could not delete glue table %s in database %s: %s",
                model_title,
                glue_database_name(),
                response,
            )
            raise HTTPException(
                status_code=503,
                detail=f"Could not delete glue table {model_title} in database {glue_database_name()}: {response}",
            )

        return model


@router.post("/model", status_code=201)
async def save_model(model: MetaModel, request: Request):
    """
    Create a new type of event, thus making the "events" endpoint ready to accept new events.
    :param request:
    :param model: model definition
    :return: newly defined event type
    """
    if get_lock_telemetry_models(request.state.config):
        raise HTTPException(
            status_code=HTTP_403_FORBIDDEN,
            detail=f"Telemetry models are locked, please contact the administrator to unlock them.",
        )

    # exclude_unset=True allows us to make the difference between a value that
    # was explicitly given with None and an omitted value
    # for default values (no default value => mandatory field)
    body = model.dict(exclude_unset=True)
    logger.debug(body)

    # create a pydantic model from the json received:
    pydantic_model = deserialize_api_model(
        body,
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )

    # check for existing models/determine if the new model is backward compatible:
    try:
        existing_model = verify_model_is_backward_compatible(pydantic_model)
    except ModelNotBackwardCompatibleError as e:
        raise HTTPException(
            status_code=HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Model contains changes that are not backward compatible "
            f"(changing field type/data protection type, making an optional "
            f"field mandatory, removing/renaming a field, or adding a mandatory field): {e.diff}. To force "
            f"breaking changes in model definition, please delete the model and re-create it (existing data"
            f" will be hidden but not lost)",
        )

    # transform back into json:
    schema = serialize_api_model(pydantic_model, delete_parent_properties=False)
    model_name = schema["event_name"]

    if existing_model is None:
        # compute new version and s3 location
        version = f"v{datetime.now(timezone.utc).strftime('%Y-%m-%d_%H-%M-%S.%f')}"
        s3_events_location = f"{FIREHOSE_OUTPUT_PATH}{model_name}/{version}/"
    else:
        version = existing_model.version
        s3_events_location = existing_model.s3_events_location

    create_hash_salts(
        os.environ["HASH_SALT_SECRET_ARN"], body["properties"], model_name, version
    )

    try:
        # MetaModel is only used to validate input, then we create a model from json we get
        store.save_model(
            Model(
                name=model_name,
                json_schema=serialize_store_model(pydantic_model),
                s3_events_location=s3_events_location,
                version=version,
            )
        )
    except Exception as e:
        logger.warning("Could not save model in store: %s", e)
        raise e

    try:
        logger.debug("Creating or updating table in glue for model %s", body)
        response = create_or_update_glue_table(
            glue_database_name(),
            model_name,
            s3_events_location,
            schema,
        )
        logger.debug("Glue table saved %s", response)
    except ClientError as e:
        logger.warning(f"error: {e}")
        raise HTTPException(status_code=503, detail=f"Unknown boto3 exception {e}")
    except Exception as e:
        logger.warning(f"error: {e}")
        raise HTTPException(status_code=503, detail=f"Unknown exception {e}")
    else:
        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            logger.error(
                "Could not create glue table %s in database %s: %s",
                model_name,
                glue_database_name(),
                response,
            )
            raise HTTPException(
                status_code=503,
                detail=f"Could not create glue table {model_name} in database {glue_database_name()}: {response}",
            )

    return {
        "model_registered": serialize_api_model(pydantic_model),
        "testing_events": generate_testing_events(pydantic_model, 4),
        # "link_to_unreal_plugin_auto_generated_code": "TODO",
    }


def create_hash_salts(
    secret_arn: str, model_properties: Dict, model_name: str, version: str
):
    """
    Create hash salts for fields that require it
    Ignores concurrent requests handling since all secret versions are stored anyway so in case of race condition, we can still fix things manually, and the probability of having such an issue is very low
    :param secret_arn:
    :param model_properties:
    :param model_name:
    :param version:
    :return:
    """
    existing_salts = read_hash_salt_secret(secret_arn)

    fields_with_salts = [
        field_name
        for field_name, field_properties in model_properties.items()
        if field_properties.get("data_protection", None) == "hashing_with_salt"
        and not existing_salts.get(model_name, {}).get(version, {}).get(field_name)
    ]

    salts_to_create = copy.deepcopy(existing_salts)

    for field_name in fields_with_salts:
        salts_to_create.setdefault(model_name, {}).setdefault(version, {})[
            field_name
            # note: we could also use kms.GenerateRandom
        ] = get_random_password()

    if not salts_to_create == existing_salts:
        logger.info("Updating hash salts secret")
        get_secrets_manager_client().put_secret_value(
            SecretId=secret_arn,
            SecretString=json.dumps(salts_to_create, separators=(",", ":")),
        )
    else:
        logger.info("No new hash salt to create")


def read_hash_salt_secret(secret_arn):
    hash_salts = json.loads(
        get_secrets_manager_client().get_secret_value(
            SecretId=secret_arn,
        )["SecretString"]
    )

    return hash_salts


def get_random_password():
    return get_secrets_manager_client().get_random_password(
        PasswordLength=64,
    )["RandomPassword"]


@router.get("/model/example/{model_name}", status_code=200)
async def get_model_example_event(model_name: str, n: int = 1):
    """
    Get examples of events you can simply copy paste and send to "events" endpoint
    :param model_name:
    :param n:
    :return:
    """
    model = store.get_model(model_name)
    pydantic_model = deserialize_store_model(
        model.json_schema,
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )
    return generate_testing_events(pydantic_model, n)


def generate_testing_events(
    model: Type[BaseTelemetryModel], number_of_events: int
) -> List[Dict]:
    store_model = serialize_store_model(model, remove_timestamp_field=False)

    custom_timestamp_fields = [
        field_name
        for field_name, field_properties in store_model["properties"].items()
        if is_timestamp_field(field_properties)
    ]

    custom_array_timestamp_fields = [
        field_name
        for field_name, field_properties in store_model["properties"].items()
        if is_array_timestamp_field(field_properties)
    ]

    testing_events = JSF(store_model).generate(number_of_events)
    testing_events = [testing_events] if number_of_events == 1 else testing_events

    # overrides timestamp field with current time, with correct format (JSF does not pick up @validator format)
    for event in testing_events:
        event["timestamp"] = datetime.utcnow().strftime(TIMESTAMP_FORMAT)

        for field_name in custom_timestamp_fields:
            event[field_name] = datetime.utcnow().strftime(TIMESTAMP_FORMAT)
        for field_name in custom_array_timestamp_fields:
            event[field_name] = [datetime.utcnow().strftime(TIMESTAMP_FORMAT)]

    for testing_event in testing_events:
        testing_event["event_name"] = store_model["title"]

    return testing_events


def verify_model_is_backward_compatible(
    new_pydantic_model: Type[BaseTelemetryModel],
) -> Model:
    try:
        old_model = store.get_model(new_pydantic_model.__name__)
    except ModelNotFoundError:
        logger.debug("Model %s does not exist yet", new_pydantic_model.__name__)
        old_model = None

    if old_model is None:
        logger.debug("No model exist for %s yet", new_pydantic_model.__name__)
        return None

    diff = ModelDifference(
        old_model.pydantic_model(
            data_key=None,
            field_hash_salts={},
            model_validation_allow_extra_fields=False,
        ),
        new_pydantic_model,
    )
    logger.debug("Diff between models %s", diff)

    if not diff.is_backward_compatible:
        raise ModelNotBackwardCompatibleError(diff)

    return old_model


def glue_database_name() -> str:
    return os.environ.get("GLUE_DATABASE_NAME")
