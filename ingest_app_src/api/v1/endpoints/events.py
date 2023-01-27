import json
import os
from functools import partial
from typing import List, Dict, Sequence, Tuple, Optional, Any, Union
from uuid import UUID

from fastapi import APIRouter, HTTPException, Body, Response, status
import boto3
from starlette.requests import Request

from api.datetime import get_utc_now
from api.model_store import store
from api.models import deserialize_store_model, TelemetryModel
from api.pydantic import pydantic_error_to_api_error
from api.v1.endpoints.events_api_result import *
from pydantic import parse_obj_as
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY, HTTP_429_TOO_MANY_REQUESTS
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
from api.xray import xray_subsegment
from log_with_context import add_logging_context, Logger


logger = Logger("events")
router = APIRouter()


MODELS_TTL_IN_SECONDS = int(os.environ.get("MODELS_TTL_IN_SECONDS", "0"))
KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = int(
    os.environ.get("KINESIS_RETRIES_STOP_AFTER_IN_SECONDS", "0")
)
ALLOW_EVENT_ID_OVERRIDE = os.environ.get(
    "ALLOW_EVENT_ID_OVERRIDE", "false"
).lower() in ["1", "true", "yes"]


@router.post("/events")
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

        with xray_subsegment("event_validation"):
            validation_results = validate_events(body, models, ALLOW_EVENT_ID_OVERRIDE)

        with xray_subsegment("event_push_to_kinesis"):
            models_versions = {
                event_name: version for event_name, (_, version) in models.items()
            }
            logger.debug("models_versions: %s", models_versions)
            kinesis_events = [e.event_obj for e in validation_results if e.is_success]

            if len(kinesis_events) > 0:
                kinesis_results = send_events_to_kinesis(
                    kinesis_events,
                    models_versions,
                )
            else:
                kinesis_results = []

            results: List[APIResult] = join_results(validation_results, kinesis_results)

        return return_response(response, results)


def return_response(response: Response, results: List[APIResult]) -> List[dict]:
    event_error_codes = set(e.error_code for e in results if not e.is_success)
    dict_results = [result.to_dict() for result in results]

    if event_error_codes == set():
        response.status_code = status.HTTP_201_CREATED
    else:
        success_in_results = any(r.is_success for r in results)

        if success_in_results:
            response.status_code = status.HTTP_207_MULTI_STATUS
        elif len(event_error_codes) == 1:
            response.status_code = event_error_codes.pop()
        else:
            response.status_code = status.HTTP_207_MULTI_STATUS

    return dict_results


def join_results(
    validation_results: List[APIResult], kinesis_results: List[APIResult]
) -> List[APIResult]:
    kinesis_results.reverse()

    result = []

    for api_result in validation_results:
        if not api_result.is_success:
            result.append(api_result)
        else:
            result.append(kinesis_results.pop())

    return result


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

    if not isinstance(body, list):
        logger.warning(
            "Events should be a list: '%s' is not a list (%s)", body, type(body)
        )
        raise HTTPException(
            status_code=HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Events payload should be a list, not {type(body)}",
        )

    for event in body:
        if not isinstance(event, dict):
            logger.warning("Event should be a dict, not %s (%s)", type(event), event)
            events.append(
                FailureApiResult(
                    error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    error_message=f"Event should be a dict, not {type(event)}",
                )
            )
        else:
            event_name = event.get("event_name")
            if event_name is None:
                logger.warning("event_name is mandatory: '%s'", event)
                events.append(
                    FailureApiResult(
                        error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                        error_message="event_name is mandatory",
                    )
                )
            elif not allow_event_id_override and "event_id" in event:
                logger.warning(
                    "event_id override is not allowed, received event_id value '%s'",
                    event.get("event_id"),
                )
                events.append(
                    FailureApiResult(
                        error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                        error_message=f"Overriding 'event_id' must be explicitly allowed in app config",
                    )
                )
            elif event_name not in models:
                logger.warning("Unknown event_name '%s': '%s'", event_name, body)
                events.append(
                    FailureApiResult(
                        error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                        error_message=f"Unknown event_name '{event_name}'",
                    )
                )
            else:
                try:
                    event_obj = parse_obj_as(models[event_name][0], event)
                    events.append(
                        SuccessApiResult(
                            event_id=event_obj.event_id, event_obj=event_obj
                        )
                    )
                except ValidationError as e:
                    xray_context = get_xray_context(os.environ.get("_X_AMZN_TRACE_ID"))
                    extra = (
                        {"data": event} if xray_context.get("Sampled", False) else {}
                    )
                    logger.warning("Invalid data: %s", e, extra=extra)
                    events.append(
                        FailureApiResult(
                            error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                            # here we could transform Pydantics validation errors
                            error_message=[
                                pydantic_error_to_api_error(e) for e in e.errors()
                            ],
                        )
                    )

    return events


def send_events_to_kinesis(
    events: List[Dict], models_versions: Dict[str, str]
) -> List[APIResult]:
    logger.debug("Parsed events", extra={"count": len(events)})
    serialized_events = [
        {
            "event_id": event.get("event_id"),
            "Data": f"{json.dumps(event, cls=CustomJSONEncoder)}\n".encode("utf-8"),
            "PartitionKey": str(event["event_id"]),
        }
        for event in map(partial(enrich_event, models_versions), events)
    ]

    logger.info(
        "Sending events to Kinesis",
        extra={
            "count": len(serialized_events),
            "size_in_bytes": sum(len(event["Data"]) for event in serialized_events),
        },
    )

    (
        failed_records,
        boto_retry_attempts,
        retry_attempts,
        total_put_time_in_seconds,
    ) = retry_put_records(get_kinesis_client(), serialized_events)

    logging_extra = {
        "events_saved": len(events) - len(failed_records),
        "failures": len(failed_records),
        "total": len(events),
        "boto_retry_attempts": boto_retry_attempts,
        "retry_attempts": retry_attempts,
        "total_put_time_in_seconds": total_put_time_in_seconds,
    }

    if len(failed_records) > 0:
        logger.warning("Could not push events to Kinesis", extra=logging_extra)
    else:
        logger.info("Pushed events to Kinesis", extra=logging_extra)

    failed_records_event_ids = [record["event_id"] for record in failed_records]
    return [
        (
            SuccessApiResult(event_id=serialized_event["event_id"])
            if serialized_event["event_id"] not in failed_records_event_ids
            else FailureApiResult(
                error_code=HTTP_429_TOO_MANY_REQUESTS,
                error_message=f"Could not push event to Kinesis",
            )
        )
        for serialized_event in serialized_events
    ]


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


# this is mocked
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
            StreamName=kinesis_stream_name(),
            Records=[
                {"Data": record["Data"], "PartitionKey": record["PartitionKey"]}
                for record in current_records
            ],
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
        return json.JSONEncoder.default(self, obj)


def kinesis_stream_name() -> str:
    return os.environ.get("KINESIS_STREAM_NAME")


kinesis_client = None


def get_kinesis_client() -> boto3.client:
    global kinesis_client

    if kinesis_client is None:
        config = Config(
            region_name=os.environ["REGION"],
            retries={"max_attempts": 20, "mode": "standard"},
        )
        kinesis_client = boto3.client("kinesis", config=config)

    return kinesis_client
