import json
import os
from functools import partial
from typing import List, Dict, Sequence, Tuple, Optional, Any, Union
from uuid import UUID

from fastapi import APIRouter, HTTPException, Body, Response, status
import boto3
from pydantic.types import Decimal
from starlette.requests import Request

from api.datetime import get_utc_now
from api.model_store import store
from api.models import deserialize_store_model, TelemetryModel
from pydantic import parse_obj_as
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY
from datetime import datetime
from api.models import TIMESTAMP_FORMAT
from botocore.config import Config
from api.logging_config import *
import logging
from timeit import default_timer
from tenacity import (
    retry,
    retry_if_result,
    wait_random_exponential,
    stop_after_delay,
    RetryError,
)
from copy import copy
from cachetools import cached, TTLCache
from api.v1.endpoints import xray_subsegment
from log_with_context import add_logging_context, Logger


logger = Logger("events")
router = APIRouter()


KINESIS_STREAM_NAME = os.environ.get("KINESIS_STREAM_NAME")
REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")
MODELS_TTL_IN_SECONDS = int(os.environ.get("MODELS_TTL_IN_SECONDS", "0"))
KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = int(
    os.environ.get("KINESIS_RETRIES_STOP_AFTER_IN_SECONDS", "0")
)
ALLOW_EVENT_ID_OVERRIDE = os.environ.get(
    "ALLOW_EVENT_ID_OVERRIDE", "false"
).lower() in ["1", "true", "yes"]


config = Config(region_name=REGION, retries={"max_attempts": 20, "mode": "standard"})
kinesis_client = boto3.client("kinesis", config=config)


@router.post("/events", status_code=201)
async def post_events(
    request: Request, body=Body(...), response: Response = Response()
):
    """
    Saves events into AWS Athena.
    :param request: raw request
    :param body: generic json
    :param response: http response
    :return:
    """
    # adding these to log context helps retrieve logs associated to X-Ray trace
    aws_request_id = (
        request.scope["aws.context"].aws_request_id
        if "aws.context" in request.scope
        else None
    )
    xray_trace_id = get_xray_context(os.environ.get("_X_AMZN_TRACE_ID")).get("Root")

    with add_logging_context(
        aws_request_id=aws_request_id, xray_trace_id=xray_trace_id
    ):
        logger.debug("Receiving events payload %s", body)

        with xray_subsegment("models_loading"):
            models = get_cached_pydantic_models()

            if not models:
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="No models are registered yet",
                )

        with xray_subsegment("event_validation"):
            events = validate_events(body, models, ALLOW_EVENT_ID_OVERRIDE)

        with xray_subsegment("event_push_to_kinesis"):
            models_versions = {
                event_name: version for event_name, (_, version) in models.items()
            }
            logger.debug("models_versions: %s", models_versions)
            events_saved, failures = send_events_to_kinesis(events, models_versions)

        if failures > 0:
            response.status_code = status.HTTP_429_TOO_MANY_REQUESTS

        return {"events_saved": events_saved, "failures": failures}


def get_xray_context(raw_context: Optional[str]) -> Dict[str, Union[str, Any]]:
    context: Dict[str, Union[str, Any]] = {}

    if raw_context is None:
        return context

    # Root=1-629e1b76-3899e68822086cea345c9ccc;Parent=6c2ad2391780c04e;Sampled=1
    for root_part in raw_context.split(";"):
        parts = root_part.split("=")
        if len(parts) == 2:
            context[parts[0]] = parts[1]

    if "Sampled" in context:
        context["Sampled"] = bool(context["Sampled"])

    return context


def validate_events(
    body: Body(...),
    models: Dict[str, Tuple[TelemetryModel, str]],
    allow_event_id_override: bool,
) -> List[Dict]:
    events = []

    try:
        if not isinstance(body, list):
            logger.warning("Events should be a list: '%s'", body)
            raise HTTPException(
                status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Events should be a list",
            )

        for event in body:
            event_name = event.get("event_name")
            if event_name is None:
                logger.warning("event_name is mandatory: '%s'", body)
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="event_name is mandatory",
                )

            if not allow_event_id_override and "event_id" in event:
                logger.warning(
                    "event_id override is not allowed, received event_id value '%s'",
                    event.get("event_id"),
                )
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail=f"Overriding 'event_id' must be explicitly allowed in app config",
                )

            if event_name not in models:
                logger.warning("Unknown event_name '%s': '%s'", event_name, body)
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail=f"Unknown event_name '{event_name}'",
                )

            events.append(parse_obj_as(models[event_name][0], event))
    except ValidationError as e:
        xray_context = get_xray_context(os.environ.get("_X_AMZN_TRACE_ID"))
        extra = {"data": event} if xray_context.get("Sampled", False) else {}
        logger.warning("Invalid data: %s", e, extra=extra)
        raise HTTPException(
            status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail=e.errors()
        )
    except Exception as e:
        logger.warning(e)
        raise e
    else:
        return events


def send_events_to_kinesis(
    events: List[Dict], models_versions: Dict[str, str]
) -> Tuple[int, int]:
    logger.debug("Parsed events", extra={"count": len(events)})
    serialized_events = [
        {
            "Data": f"{json.dumps(event, cls=CustomJSONEncoder)}\n".encode("utf-8"),
            "PartitionKey": str(event["event_id"]),
        }
        for event in map(partial(enrich_event, models_versions), events)
    ]

    (
        failed_records,
        boto_retry_attempts,
        retry_attempts,
        total_put_time_in_seconds,
    ) = retry_put_records(kinesis_client, serialized_events)

    logging_extra = {
        "events_saved": len(events) - len(failed_records),
        "failures": len(failed_records),
        "total": len(events),
        "boto_retry_attempts": boto_retry_attempts,
        "retry_attempts": retry_attempts,
        "total_put_time_in_seconds": total_put_time_in_seconds,
    }

    if len(failed_records) > 0:
        logger.warning("Could not push events to Firehose", extra=logging_extra)
    else:
        logger.info("Pushed events to Firehose", extra=logging_extra)

    return len(events) - len(failed_records), len(failed_records)


@cached(cache=TTLCache(maxsize=10, ttl=MODELS_TTL_IN_SECONDS))
def get_cached_pydantic_models() -> Dict[str, Tuple[TelemetryModel, str]]:
    try:
        return {
            m.name: (deserialize_store_model(m.json_schema), m.version)
            for m in store.get_models_cached()
        }
    except Exception as e:
        logger.exception(e)
        raise e


def enrich_event(
    models_versions: Dict[str, str], event: TelemetryModel
) -> dict[str, ...]:
    event_dict = event.dict()
    event_dict["event_id"] = str(event_dict["event_id"])
    event_dict["version"] = models_versions[event_dict["event_name"]]
    event_dict["ingest_timestamp"] = get_utc_now()
    return event_dict


def retry_put_records(client, records_to_send: List[Dict[str, Sequence[object]]]):
    current_records = copy(records_to_send)
    retries = {"boto_retry_attempts": 0, "retry_attempts": 0}

    @retry(
        wait=wait_random_exponential(multiplier=1),
        retry=retry_if_result(lambda records: len(records) > 0),
        stop=stop_after_delay(KINESIS_RETRIES_STOP_AFTER_IN_SECONDS),
    )
    def _put_records():
        kinesis_response = client.put_records(
            StreamName=KINESIS_STREAM_NAME, Records=current_records
        )

        logger.debug("kinesis_response %s", kinesis_response)

        retries["boto_retry_attempts"] += kinesis_response["ResponseMetadata"][
            "RetryAttempts"
        ]
        retries["retry_attempts"] += 1

        remove_successful_records(current_records, kinesis_response["Records"])
        return current_records

    try:
        start = default_timer()
        _put_records()
    except RetryError as e:
        logger.info("_put_records retry error %s", e)
    except Exception as e:
        logger.error(e)
        raise e
    finally:
        end = default_timer()
        return (
            current_records,
            retries["boto_retry_attempts"],
            retries["retry_attempts"],
            (end - start),
        )


# https://docs.aws.amazon.com/firehose/latest/APIReference/API_PutRecordBatch.html
def is_successful_response(response: dict[str, ...]) -> bool:
    return "SequenceNumber" in response


def remove_successful_records(
    records: list[dict], request_responses: list[dict]
) -> None:
    removed = 0
    for index, response in enumerate(request_responses):
        if is_successful_response(response):
            records.pop(index - removed)
            removed += 1


class CustomJSONEncoder(json.JSONEncoder):
    def default(self, obj):
        if isinstance(obj, datetime):
            return datetime.strftime(obj, TIMESTAMP_FORMAT)
        elif isinstance(obj, UUID):
            return str(obj)
        elif isinstance(obj, Decimal):
            return float(obj)
        return json.JSONEncoder.default(self, obj)
