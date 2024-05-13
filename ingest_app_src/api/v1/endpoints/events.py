import json
import os
from collections import defaultdict
from functools import partial
from ipaddress import IPv4Address
from typing import List, Dict, Tuple
from uuid import UUID

from fastapi import APIRouter, HTTPException, Body, Response, status
from starlette.datastructures import Headers
from starlette.requests import Request

from api.config import get_model_validation_allow_extra_fields
from api.datetime import get_utc_now
from api.kms import KMSDataKey, create_data_key
from api.model_store import store
from api.pydantic import pydantic_error_to_api_error
from api.v1.endpoints.boto_clients import get_secrets_manager_client
from api.v1.endpoints.events_api_result import *
from pydantic import parse_obj_as
from pydantic.error_wrappers import ValidationError, ErrorWrapper
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY, HTTP_429_TOO_MANY_REQUESTS
from datetime import datetime
from api.models import (
    TIMESTAMP_FORMAT,
    HTTP_HEADER_CLIENT_IP_TYPE,
    HTTP_HEADER_CLIENT_COUNTRY_TYPE,
    BaseTelemetryModel,
    RESERVED_FIELD_NAMES,
)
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
from api.xray import xray_subsegment, XRayContext

logger = get_ingest_app_logger()
router = APIRouter()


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
    metrics_sender = MetricsSender.from_environment(
        function_name=os.environ.get("AWS_LAMBDA_FUNCTION_NAME"),
        xray_context=request.state.xray_context,
    )

    logger.info("Receiving events payload", extra={"body": body})

    with xray_subsegment("models_loading"):
        models = get_cached_pydantic_models(request.state.config)

    with xray_subsegment("event_validation"):
        validation_results = validate_events(
            body,
            request,
            models,
            request.state.config["allow_event_id_override"],
            request.state.config["logging"].get(
                "error_logging_mode", "ONLY_IF_XRAY_SAMPLED"
            ),
            request.state.xray_context,
        )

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
                request.state.config["kinesis_config"],
                request.state.config["model_validation"]["allow_extra_fields"],
                metrics_sender,
            )
        else:
            kinesis_results = []

        results: List[APIResult] = join_results(validation_results, kinesis_results)

    return return_response(response, results, metrics_sender)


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


def validate_events(
    body: Body(...),
    request: Request,
    models: Dict[str, Tuple[TelemetryModel, str]],
    allow_event_id_override: bool,
    error_logging_mode: str,
    xray_context: XRayContext,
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
                logger.warning("Unknown event_name '%s'", event_name)
                events.append(
                    FailureApiResult(
                        error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                        error_message=f"Unknown event_name '{event_name}'",
                    )
                )
            else:
                try:
                    model = models[event_name][0]

                    # set value in event so validators are applied
                    set_dynamic_default_values(model, event, request)
                    event_obj = parse_obj_as(model, event)

                    events.append(
                        SuccessApiResult(
                            event_id=event_obj.event_id, event_obj=event_obj
                        )
                    )
                except ValidationError as e:
                    # log the event data in warning level if the trace is sampled
                    errors = [pydantic_error_to_api_error(e) for e in e.errors()]

                    if error_logging_mode == "ALWAYS" or (
                        error_logging_mode == "ONLY_IF_XRAY_SAMPLED"
                        and xray_context.xray_sampled
                    ):
                        extra = {
                            "data": event,
                            "errors": errors,
                        }
                    else:
                        extra = {}

                    logger.warning("Invalid data", extra=extra)
                    events.append(
                        FailureApiResult(
                            error_code=HTTP_422_UNPROCESSABLE_ENTITY,
                            # here we could transform Pydantics validation errors
                            error_message=errors,
                        )
                    )

    return events


def set_dynamic_default_values(model, event: Dict, request: Request):

    """
    Sets the dynamic default values for the event.  Currently, these all come from the request headers.
    """

    logger.debug(f"headers in request: {request.headers}")

    # for each field, if that field is set dynamically, then attempt to set the value.
    for field_name, field in model.__fields__.items():
        dynamic_default_value = field.field_info.extra.get("extra", {}).get(
            "dynamic_default_value"
        )

        if dynamic_default_value == HTTP_HEADER_CLIENT_IP_TYPE:
            if event.get(field_name) is not None:
                raise ValidationError(
                    errors=[
                        ErrorWrapper(
                            ValueError(
                                f"Setting value for {HTTP_HEADER_CLIENT_IP_TYPE} fields is not allowed"
                            ),
                            loc=field_name,
                        )
                    ],
                    model=model,
                )

            client_ip = get_client_ip_from_http_headers(request.headers)

            if client_ip is not None:
                logger.debug("Setting %s to '%s'", field_name, client_ip)
                event[field_name] = client_ip
            else:
                # just in case someone tried to send the value
                event.pop(field_name, None)

        elif dynamic_default_value == HTTP_HEADER_CLIENT_COUNTRY_TYPE:
            if event.get(field_name) is not None:
                raise ValidationError(
                    errors=[
                        ErrorWrapper(
                            ValueError(
                                f"Setting value for {HTTP_HEADER_CLIENT_COUNTRY_TYPE} fields is not allowed"
                            ),
                            loc=field_name,
                        )
                    ],
                    model=model,
                )

            client_country = request.headers.get("cloudfront-viewer-country")

            if client_country is not None:
                logger.debug("Setting %s to '%s'", field_name, client_country)
                event[field_name] = client_country
            else:
                # just in case someone tried to send the value
                event.pop(field_name, None)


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
    kinesis_config: Dict[str, Any],
    model_validation_allow_extra_fields: bool,
    metrics_sender: MetricsSender,
) -> List[APIResult]:
    logger.debug("Parsed events", extra={"count": len(events)})
    ingest_timestamp = get_utc_now()

    extra_fields_metrics = defaultdict(int)

    serialized_events = [
        SerializedRecord(
            event_id=event.get("event_id"),
            data=f"{json.dumps(event, cls=CustomJSONEncoder)}\n".encode("utf-8"),
            partition_key=str(event["event_id"]),
        )
        for event in map(
            partial(
                enrich_and_prepare_event,
                models_versions,
                ingest_timestamp,
                model_validation_allow_extra_fields,
                extra_fields_metrics,
            ),
            events,
        )
    ]

    metrics_sender.send_metric(
        {
            "events_with_extra_fields": (
                extra_fields_metrics["events_with_extra_fields"],
                "Count",
            ),
        }
    )

    kinesis_data_size_in_bytes = sum(len(event.data) for event in serialized_events)
    logger.info(
        "Sending events to Kinesis",
        extra={
            "count": len(serialized_events),
            "size_in_bytes": kinesis_data_size_in_bytes,
        },
    )

    # import here to allow for mocking
    from api.v1.endpoints.boto_clients import get_kinesis_client

    put_records_result = retry_put_records(
        get_kinesis_client(), kinesis_config, serialized_events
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
            "total_kinesis_data_size_in_bytes": (
                kinesis_data_size_in_bytes,
                "Bytes",
            ),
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


model_cache = None
data_key = None
"""
Each lambda instance creates its own data key to encrypt fields flagged with 'data_protection=encryption' in the model.
Data keys will be different for each lambda instance, but the same for all events processed by that instance.
This is not an issue since encrypted data key is stored along the encrypted data so decryption can be done.
"""


def get_cached_pydantic_models(
    config: Dict[str, Any]
) -> Dict[str, Tuple[TelemetryModel, str]]:
    global model_cache
    global data_key

    models_ttl_in_seconds = config["models_ttl_in_seconds"]

    if data_key is None:
        data_key = get_kms_data_key()

    if model_cache is None:
        logger.debug("model_cache is None, initializing cache")
        model_cache = TTLCache(maxsize=10, ttl=models_ttl_in_seconds)
    elif model_cache.ttl != models_ttl_in_seconds:
        logger.debug("model_cache.ttl != models_ttl_in_seconds, reinitializing cache")
        model_cache = TTLCache(maxsize=10, ttl=models_ttl_in_seconds)

    @cached(cache=model_cache)
    def inner_get_cached_pydantic_models():
        # Fetch the salts from SecretsManager (they have the same cache lifecycle as the models)
        logger.info(f"Fetching hash salts from SecretsManager")
        hash_salts = get_hash_salts()

        try:
            return {
                m.name: (
                    deserialize_store_model(
                        m.json_schema,
                        data_key,
                        hash_salts.get(m.name, {}).get(m.version),
                        get_model_validation_allow_extra_fields(config),
                    ),
                    m.version,
                )
                for m in store.get_models_cached()
            }
        except Exception as e:
            logger.exception(e)
            raise e

    return inner_get_cached_pydantic_models()


def get_kms_data_key() -> KMSDataKey:
    return create_data_key(
        cmk_key_alias=os.environ["KMS_KEY_ALIAS_FOR_DATA_ENCRYPTION"],
        key_spec="AES_256",
    )


def get_hash_salts() -> Dict[str, Dict[str, Dict[str, str]]]:
    """
    Fetches the hash salts from SecretsManager
    {model_name: {version: {field_name: salt}}}
    :return:
    """
    return json.loads(
        get_secrets_manager_client().get_secret_value(
            SecretId=os.environ["HASH_SALT_SECRET_ARN"]
        )["SecretString"]
    )


def enrich_and_prepare_event(
    models_versions: Dict[str, str],
    ingest_timestamp: datetime,
    model_validation_allow_extra_fields: bool,
    extra_fields_metrics: Dict[str, int],
    event: BaseTelemetryModel,
) -> dict[str, ...]:
    event_dict = event.dict()

    if model_validation_allow_extra_fields:
        extra_fields = {
            # key: event[key] for key in event.extra_fields
            key: value
            for key, value in event_dict.items()
            if key not in event.schema()["properties"]
            and key not in RESERVED_FIELD_NAMES
        }

        if extra_fields:
            extra_fields_metrics["events_with_extra_fields"] += 1
            logger.warning(
                "Extra fields",
                extra={
                    "event_id": event.event_id,
                    "ingest_timestamp": ingest_timestamp.strftime(TIMESTAMP_FORMAT),
                    "model": event.event_name,
                    "count": len(extra_fields),
                    "fields": sorted(list(extra_fields.keys())),
                },
            )

        event_dict["extra_fields"] = json.dumps(
            extra_fields, separators=(",", ":"), sort_keys=True
        )

        for extra_fields_name in extra_fields:
            event_dict.pop(extra_fields_name)

    event_dict["event_id"] = str(event_dict["event_id"])
    event_dict["version"] = models_versions[event_dict["event_name"]]
    event_dict["ingest_timestamp"] = ingest_timestamp

    return event_dict


# this is mocked
def retry_put_records(
    client, kinesis_config: Dict[str, Any], records_to_send: List[SerializedRecord]
) -> PutRecordsResult:
    current_records = copy(records_to_send)
    aggregated_record_max_size = kinesis_config["aggregated_record_max_size_in_bytes"]
    aggregate_kinesis_records = aggregated_record_max_size > 0

    if aggregate_kinesis_records:
        non_aggregated_records_number = len(current_records)

        if logger.base_logger.getEffectiveLevel() == logging.DEBUG:
            unaggregated_records_size = sum(
                len(record.data) for record in current_records
            )

        aggregation_start = default_timer()
        current_records, aggregation_failed_records = aggregate_records(
            current_records, aggregated_record_max_size
        )
        aggregation_duration = default_timer() - aggregation_start
        aggregated_records_number = len(current_records)

        if logger.base_logger.getEffectiveLevel() == logging.DEBUG:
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
        stop=stop_after_delay(kinesis_config["kinesis_retries_stop_after_in_seconds"]),
    )
    def _put_records():
        # FIXME Each PutRecords request can support up to 500 records. Each record in the request can be as large as 1 MB, up to a limit of 5 MB for the entire request, including partition keys.
        kinesis_response = client.put_records(
            StreamName=kinesis_stream_name(),
            Records=[
                {"Data": record.data, "PartitionKey": record.partition_key}
                for record in current_records[
                    : kinesis_config["kinesis_max_records_per_put"]
                ]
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
        elif isinstance(obj, IPv4Address):
            return obj.exploded
        return json.JSONEncoder.default(self, obj)


def kinesis_stream_name() -> str:
    return os.environ["KINESIS_STREAM_NAME"]


def get_client_ip_from_http_headers(headers: Headers) -> Optional[str]:
    # CloudFront-Viewer-Address does not seem to be available with our current setup
    # it's unclear how request.client.host works
    # so we use the good old x-forwarded-for
    x_forwarded_for = headers.get("x-forwarded-for", "").strip()
    logger.debug("x_forwarded_for: %s", x_forwarded_for)
    x_forwarded_for = (
        [ip.strip() for ip in x_forwarded_for.split(",")]
        if x_forwarded_for != ""
        else []
    )

    if len(x_forwarded_for) <= 1:
        client_ip = None
    else:
        # second to last is the client ip (last is CloudFront)
        client_ip = x_forwarded_for[-2].strip()

    return client_ip
