import json
import os
from collections import defaultdict
from functools import partial
from typing import List, Dict, Tuple, Any, Union, Optional
from uuid import UUID

from fastapi import APIRouter, HTTPException, Body, Response, status
import boto3
from starlette.requests import Request

from api.datetime import get_utc_now
from api.model_store import store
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
from aws_kinesis_agg.aggregator import RecordAggregator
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

from api.metrics import MetricsSender
from api.xray import xray_subsegment
from log_with_context import add_logging_context


logger = get_ingest_app_logger()
router = APIRouter()


MODELS_TTL_IN_SECONDS = int(os.environ.get("MODELS_TTL_IN_SECONDS", "0"))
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
    context = get_context_from_request(request)
    metrics_sender = MetricsSender.from_environment(
        function_name=os.environ.get("AWS_LAMBDA_FUNCTION_NAME"), **context
    )

    print("====================post_events====================")
    print("logger", logger)

    logger.debug('Test debug log')
    logger.info('Test info log')
    logger.warn('Test warn log')

    # TODO this should be done in a middleware
    with add_logging_context(**context):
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
                    get_aggregated_record_max_size_in_bytes(),
                    metrics_sender,
                )
            else:
                kinesis_results = []

            results: List[APIResult] = join_results(validation_results, kinesis_results)

        return return_response(response, results, metrics_sender)


def get_context_from_request(request: Request) -> Dict[str, Any]:
    return {
        "aws_request_id": (
            request.scope["aws.context"].aws_request_id
            if "aws.context" in request.scope
            else None
        ),
        "xray_trace_id": get_xray_context(os.environ.get("_X_AMZN_TRACE_ID")).get(
            "Root"
        ),
    }


def return_response(
    response: Response, results: List[APIResult], metrics_sender: MetricsSender
) -> List[dict]:
    aggregated_events_return_codes = defaultdict(int)

    for result in results:
        if result.is_success:
            aggregated_events_return_codes[status.HTTP_201_CREATED] += 1
        else:
            aggregated_events_return_codes[result.error_code] += 1

    metrics = {
        str(code): (value, "Count")
        for code, value in aggregated_events_return_codes.items()
    }
    metrics["total"] = (sum(aggregated_events_return_codes.values()), "Count")
    metrics_sender.send_metric(metrics)

    if len(aggregated_events_return_codes) == 1:
        response.status_code = next(iter(aggregated_events_return_codes))
    else:
        response.status_code = status.HTTP_207_MULTI_STATUS

    return [result.to_dict() for result in results]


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


@dataclass
class SerializedRecord:
    event_id: str
    data: bytes
    partition_key: str


@dataclass
class AggregatedRecord:
    partition_key: str
    data: bytes
    matching_records: List[SerializedRecord]

    @classmethod
    def from_kinesis_aggregated_record(
        cls, kinesis_aggregated_record, matching_records: List[SerializedRecord]
    ):
        (
            partition_key,
            explicit_hash_key,
            data,
        ) = kinesis_aggregated_record.get_contents()
        return cls(
            partition_key=partition_key,
            data=data,
            matching_records=matching_records,
        )


@dataclass
class PutRecordsResult:
    failed_records_results: List[FailureApiResult]
    boto_retry_attempts: int
    put_records_calls: int
    total_aggregation_time_in_seconds: float
    total_put_time_in_seconds: float
    non_aggregated_records_number: int
    aggregated_records_number: int


def send_events_to_kinesis(
    events: List[Dict],
    models_versions: Dict[str, str],
    aggregated_record_max_size: int,
    metrics_sender: MetricsSender,
) -> List[APIResult]:
    logger.debug("Parsed events", extra={"count": len(events)})
    serialized_events = [
        SerializedRecord(
            event_id=event.get("event_id"),
            data=f"{json.dumps(event, cls=CustomJSONEncoder)}\n".encode("utf-8"),
            partition_key=str(event["event_id"]),
        )
        for event in map(partial(enrich_event, models_versions), events)
    ]

    logger.info(
        "Sending events to Kinesis",
        extra={
            "count": len(serialized_events),
            "size_in_bytes": sum(len(event.data) for event in serialized_events),
        },
    )

    put_records_result = retry_put_records(
        get_kinesis_client(), serialized_events, aggregated_record_max_size
    )

    logging_extra = {
        "events_saved": len(events) - len(put_records_result.failed_records_results),
        "failures": len(put_records_result.failed_records_results),
        "total": len(events),
        "boto_retry_attempts": put_records_result.boto_retry_attempts,
        "put_records_calls": put_records_result.put_records_calls,
        "total_put_time_in_seconds": put_records_result.total_put_time_in_seconds,
        "total_aggregation_time_in_seconds": put_records_result.total_aggregation_time_in_seconds,
    }

    metrics_sender.send_metric(
        {
            "non_aggregated_records_number": (
                put_records_result.non_aggregated_records_number,
                "Count",
            ),
            "aggregated_records_number": (
                put_records_result.aggregated_records_number,
                "Count",
            ),
            "boto_retry_attempts": (put_records_result.boto_retry_attempts, "Count"),
            "put_records_calls": (put_records_result.put_records_calls, "Count"),
            "total_put_time_in_milliseconds": (
                put_records_result.total_put_time_in_seconds * 1000,
                "Milliseconds",
            ),
            "total_aggregation_time_in_milliseconds": (
                put_records_result.total_aggregation_time_in_seconds * 1000,
                "Milliseconds",
            ),
        }
    )

    if len(put_records_result.failed_records_results) > 0:
        logger.warning("Could not push events to Kinesis", extra=logging_extra)
    else:
        logger.info("Pushed events to Kinesis", extra=logging_extra)

    failed_records_results = {
        result.event_id: result for result in put_records_result.failed_records_results
    }

    return [
        (
            SuccessApiResult(event_id=serialized_event.event_id)
            if serialized_event.event_id not in failed_records_results
            else failed_records_results[serialized_event.event_id]
        )
        # guaranties the order of the events (that must remain the same as in the http request)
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
def retry_put_records(
    client, records_to_send: List[SerializedRecord], aggregated_record_max_size: int
) -> PutRecordsResult:
    current_records = copy(records_to_send)
    aggregate_kinesis_records = aggregated_record_max_size > 0

    if aggregate_kinesis_records:
        non_aggregated_records_number = len(current_records)

        if logger.getEffectiveLevel() == logging.DEBUG:
            unaggregated_records_size = sum(
                len(record.data) for record in current_records
            )

        aggregation_start = default_timer()
        current_records, aggregation_failed_records = aggregate_records(
            current_records, aggregated_record_max_size
        )
        aggregation_duration = default_timer() - aggregation_start
        aggregated_records_number = len(current_records)

        if logger.getEffectiveLevel() == logging.DEBUG:
            logger.debug(
                "Aggregated %d records (%d bytes) into %d records (%d bytes)",
                non_aggregated_records_number,
                unaggregated_records_size,
                len(current_records),
                sum(len(record.data) for record in current_records),
            )
    else:
        non_aggregated_records_number = len(current_records)
        aggregated_records_number = non_aggregated_records_number
        aggregation_duration = 0

    retries = {"boto_retry_attempts": 0, "put_records_calls": 0}

    @retry(
        wait=wait_random_exponential(multiplier=1),
        retry=retry_if_result(lambda records: len(records) > 0),
        stop=stop_after_delay(get_kinesis_retries_stop_after_in_seconds()),
    )
    def _put_records():
        kinesis_response = client.put_records(
            StreamName=kinesis_stream_name(),
            Records=[
                {"Data": record.data, "PartitionKey": record.partition_key}
                for record in current_records[: get_kinesis_max_records_per_put()]
            ],
        )

        logger.debug("kinesis_response %s", kinesis_response)

        retries["boto_retry_attempts"] += kinesis_response["ResponseMetadata"][
            "RetryAttempts"
        ]
        retries["put_records_calls"] += 1

        remove_successful_records(current_records, kinesis_response["Records"])
        return current_records

    try:
        put_records_start = default_timer()
        _put_records()
    except RetryError as e:
        logger.info("_put_records retry error %s", e)
    except Exception as e:
        logger.error(e)
        raise e
    finally:
        put_records_end = default_timer()

        # at this point, current records contains only the failed records
        if aggregate_kinesis_records:
            current_records = unaggregate_records(current_records)

        current_records = [
            FailureApiResult(
                error_code=HTTP_429_TOO_MANY_REQUESTS,
                error_message=f"Could not push event to Kinesis",
                event_id=record.event_id,
            )
            for record in current_records
        ]

        if aggregate_kinesis_records:
            current_records += [
                FailureApiResult(
                    error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                    error_message=f"Event too large to be sent to Kinesis ({len(record.data)} encoded chars > {aggregated_record_max_size} bytes))",
                    event_id=record.event_id,
                )
                for record in aggregation_failed_records
            ]

        return PutRecordsResult(
            failed_records_results=current_records,
            boto_retry_attempts=retries["boto_retry_attempts"],
            put_records_calls=retries["put_records_calls"],
            total_aggregation_time_in_seconds=aggregation_duration,
            total_put_time_in_seconds=put_records_end - put_records_start,
            non_aggregated_records_number=non_aggregated_records_number,
            aggregated_records_number=aggregated_records_number,
        )


def aggregate_records(
    serialized_records: List[SerializedRecord], aggregated_record_max_size: int
) -> Tuple[List[AggregatedRecord], List[SerializedRecord]]:
    kinesis_aggregator = RecordAggregator(max_size=aggregated_record_max_size)
    matching_records = []
    aggregated_records = []
    failed_records = []

    for event in serialized_records:
        try:
            kinesis_aggregated_record = kinesis_aggregator.add_user_record(
                event.partition_key,
                event.data,
                # we do not pass explicit hash key, so it will be calculated by Kinesis
            )
        except ValueError as e:
            if "too big to fit inside a single agg record" in e.args[0]:
                failed_records.append(event)
            else:
                raise e
        else:
            if kinesis_aggregated_record:
                aggregated_event = AggregatedRecord.from_kinesis_aggregated_record(
                    kinesis_aggregated_record, matching_records
                )
                matching_records = []
                aggregated_records.append(aggregated_event)

            matching_records.append(event)

    if (kinesis_aggregated_record := kinesis_aggregator.clear_and_get()) is not None:
        aggregated_records.append(
            AggregatedRecord.from_kinesis_aggregated_record(
                kinesis_aggregated_record, matching_records
            )
        )

    return aggregated_records, failed_records


def unaggregate_records(
    aggregated_records: List[AggregatedRecord],
) -> List[SerializedRecord]:
    return [
        record
        for aggregated_record in aggregated_records
        for record in aggregated_record.matching_records
    ]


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
    return os.environ["KINESIS_STREAM_NAME"]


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


def get_kinesis_retries_stop_after_in_seconds():
    return int(os.environ.get("KINESIS_RETRIES_STOP_AFTER_IN_SECONDS", 0))


def get_kinesis_max_records_per_put():
    return int(os.environ.get("KINESIS_MAX_RECORDS_PER_PUT", 500))


def get_aggregated_record_max_size_in_bytes():
    return int(os.environ.get("AGGREGATED_RECORD_MAX_SIZE_IN_BYTES", 0))
