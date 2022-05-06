import json
import os
from typing import Callable, List, Dict, Sequence

from aws_xray_sdk.core.exceptions.exceptions import SegmentNotFoundException
from fastapi import APIRouter, HTTPException, Body, Response, status
import boto3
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
from aws_xray_sdk.core import patch, xray_recorder


libs_to_patch = ("boto3",)
# patch(libs_to_patch)


router = APIRouter()


KINESIS_STREAM_NAME = os.environ.get("KINESIS_STREAM_NAME")
REGION = os.environ.get("REGION", "NOT-A-REAL-REGION")
logger = logging.getLogger("events")
MODELS_TTL_IN_SECONDS = int(os.environ.get("MODELS_TTL_IN_SECONDS", "0"))
KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = int(
    os.environ.get("KINESIS_RETRIES_STOP_AFTER_IN_SECONDS", "0")
)


config = Config(region_name=REGION, retries={"max_attempts": 20, "mode": "standard"})
kinesis_client = boto3.client("kinesis", config=config)


@router.post("/events", status_code=201)
async def post_events(body=Body(...), response: Response = Response()):
    """
    :param body: generic json
    :param response: http response
    :return:
    """
    logger.debug("Receiving events payload %s", body)

    with xray_subsegment("models_loading"):
        models = get_cached_pydantic_models()

        if not models:
            raise HTTPException(
                status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                detail="No models are registered yet",
            )

    with xray_subsegment("event_validation"):
        events = validate_events(body, models)

    with xray_subsegment("event_push_to_kinesis"):
        events_saved, failures = send_events_to_kinesis(events)

    if failures > 0:
        response.status_code = status.HTTP_429_TOO_MANY_REQUESTS

    return {"events_saved": events_saved, "failures": failures}


def validate_events(body: Body(...), models: Dict[str, TelemetryModel]) -> List[Dict]:
    events = []

    try:
        if not isinstance(body, list):
            raise HTTPException(
                status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Events should be a list",
            )

        for event in body:
            event_name = event.get("event_name")
            if event_name is None:
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="event_name is mandatory",
                )

            if event_name not in models:
                raise HTTPException(
                    status_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    detail=f"Unknown event_name '{event_name}'",
                )

            events.append(parse_obj_as(models[event_name], event))
    except ValidationError as e:
        logger.warning("Invalid data: %s", e)
        raise HTTPException(
            status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail=e.errors()
        )
    except Exception as e:
        logger.error(e)
        raise e
    else:
        return events


def send_events_to_kinesis(events: List[Dict]) -> Dict[str, int]:
    logger.debug("Parsed events", extra={"count": len(events)})
    serialized_events = [
        {
            "Data": f"{json.dumps(event)}\n".encode("utf-8"),
            "PartitionKey": str(event["event_id"]),
        }
        for event in map(append_timestamp_value, events)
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


class xray_subsegment(object):
    def __init__(self, subsegment_name):
        self.subsegment_name = subsegment_name

    def __enter__(self):
        _run_if_current_segment_exists(
            lambda: xray_recorder.begin_subsegment(self.subsegment_name)
        )

    def __exit__(self, type, value, traceback):
        safe_xray_end_subsegment()


def safe_xray_begin_subsegment(subsegment_name: str) -> None:
    _run_if_current_segment_exists(
        lambda: xray_recorder.begin_subsegment(subsegment_name)
    )


def safe_xray_end_subsegment() -> None:
    _run_if_current_segment_exists(lambda: xray_recorder.end_subsegment())


def _run_if_current_segment_exists(fn: Callable[[], None]) -> None:
    try:
        xray_recorder.current_segment()
    except SegmentNotFoundException:
        # catch SegmentNotFoundException to be able to run code in local
        ...
    else:
        fn()


@cached(cache=TTLCache(maxsize=10, ttl=MODELS_TTL_IN_SECONDS))
def get_cached_pydantic_models() -> Dict[str, TelemetryModel]:
    return {
        m["properties"]["event_name"]["default"]: deserialize_store_model(m)
        for m in store.get_models()
    }


def append_timestamp_value(event: TelemetryModel) -> dict[str, ...]:
    event_dict = event.dict()
    event_dict["event_id"] = str(event_dict["event_id"])
    timestamp = datetime.strptime(event_dict["timestamp"], TIMESTAMP_FORMAT)
    event_dict["year"] = timestamp.year
    event_dict["month"] = timestamp.month
    event_dict["day"] = timestamp.day
    event_dict["hour"] = timestamp.hour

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
