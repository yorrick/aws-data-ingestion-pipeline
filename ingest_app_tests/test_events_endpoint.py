import os
from ipaddress import IPv4Address
from typing import List, Optional
from unittest import mock
import pytest

from fastapi.testclient import TestClient
from pydantic import Field

from api.logging_config import configure_logging
from api.main import app
from api.metrics import MetricsSender, NoOpMetricsSender
from api.models import (
    TelemetryModel,
    TIMESTAMP_FORMAT,
    serialize_store_model,
    HTTP_HEADER_CLIENT_IP_TYPE,
)
from api.v1.endpoints.events import remove_successful_records
import api.v1.endpoints.events
from api.model_store import InMemoryModelStore, Model
import json
from datetime import datetime

from ingest_app_tests.test_utils import (
    event_response_assertions,
    KinesisClientMock,
    any_value,
    save_telemetry_model,
)

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("ingest_app_tests/models/tim_bit.json", "r", encoding="utf-8").read()
)
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56, "name": "chocolate tim"}]


def test_no_model_registered(secrets_manager_client, kinesis_client, mocker):
    """When no model is registered, we cannot send anything to API"""
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch.object(store, "get_models", return_value=[])
    mocker.patch.object(store, "get_models_cached", return_value=[])
    # TODO copy this
    mocker.patch.object(
        kinesis_client, "put_records", return_value={"FailedPutCount": 0}
    )
    event_response_assertions(
        client.post("/v1/events", json=[{"event_name": "ping"}]), 422, 422
    )
    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()
    kinesis_client.put_records.assert_not_called()


def test_send_events(
    secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    save_telemetry_model(model_store, User)

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                }
            ],
        )
    )


def test_send_events_with_kinesis_message_aggregation(
    mocker, secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    save_telemetry_model(model_store, User)

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                "aggregated_record_max_size_in_bytes": 300,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name a name a name a name a name a namea namea namea namea namea namea namea namea namea namea name",
                },
            ],
        ),
        422,
        response_payload=[
            {
                "error_code": 422,
                "error_message": "Event too large to be sent to Kinesis (308 encoded chars > 300 bytes))",
            }
        ],
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                },
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name a name a name a name a name a namea namea namea namea namea namea namea namea namea namea name",
                },
            ],
        ),
        207,
        response_payload=[
            {"event_id": any_value},
            {
                "error_code": 422,
                "error_message": "Event too large to be sent to Kinesis (308 encoded chars > 300 bytes))",
            },
        ],
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                "aggregated_record_max_size_in_bytes": 1000,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                },
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name a name a name a name a name a namea namea namea namea namea namea namea namea namea namea name",
                },
            ],
        ),
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                "aggregated_record_max_size_in_bytes": 750,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                },
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name a name a name a name a name a namea namea namea namea namea namea namea namea namea namea name",
                },
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                },
            ],
        ),
        201,
        response_payload=[
            {"event_id": any_value},
            {"event_id": any_value},
            {"event_id": any_value},
        ],
    )


def test_send_put_records_max_events(
    mocker, secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    """
    put_records can only handle 500 events at a time
    """

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name: str

    save_telemetry_model(model_store, User)

    event_429_response = {
        "error_code": 429,
        "error_message": "Could not push event to Kinesis",
    }

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 2,
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                }
            ]
            * 3,
        ),
        207,
        response_payload=[
            {"event_id": any_value},
            {"event_id": any_value},
            event_429_response,
        ],
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 1,
                "kinesis_max_records_per_put": 2,
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                }
            ]
            * 3,
        ),
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 2,
                "aggregated_record_max_size_in_bytes": 1000,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "user",
                    "id": 1,
                    "name": "a name",
                }
            ]
            * 10,
        ),
        207,
        response_payload=[
            {"event_id": any_value},
            {"event_id": any_value},
            {"event_id": any_value},
            {"event_id": any_value},
            {"event_id": any_value},
            {"event_id": any_value},
            event_429_response,
            event_429_response,
            event_429_response,
            event_429_response,
        ],
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 100,
                "kinesis_max_records_per_put": 2,
                "aggregated_record_max_size_in_bytes": 1000,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    metrics_sender = mock.Mock(wraps=NoOpMetricsSender())
    with mock.patch.object(
        MetricsSender, "from_environment", return_value=metrics_sender
    ):
        event_response_assertions(
            client.post(
                "/v1/events",
                json=[
                    {
                        "timestamp": current_timestamp,
                        "event_name": "user",
                        "id": 1,
                        "name": "a name",
                    }
                ]
                * 20,
            ),
        )

        expected_call_count = 3
        assert metrics_sender.send_metric.call_count == expected_call_count
        put_records_metrics = metrics_sender.send_metric.call_args_list[
            expected_call_count - 2
        ].args[0]
        assert put_records_metrics["non_aggregated_records_number"][0] == 20
        assert put_records_metrics["aggregated_records_number"][0] == 7
        assert put_records_metrics["boto_retry_attempts"][0] == 0
        # 4 calls because we have 7 aggregated records to send in batches of 2
        assert put_records_metrics["put_records_calls"][0] == 4


def test_metrics(
    mocker, secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name: str

    save_telemetry_model(model_store, User)

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 1,
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )
    metrics_sender = mock.Mock(wraps=NoOpMetricsSender())
    with mock.patch.object(
        MetricsSender, "from_environment", return_value=metrics_sender
    ):
        event_response_assertions(
            client.post(
                "/v1/events",
                json=[
                    {
                        "timestamp": current_timestamp,
                        "event_name": "user",
                        "id": 1,
                        "name": "a name",
                    },
                    {
                        "timestamp": current_timestamp,
                        "event_name": "user",
                        "id": 1,
                        "name": 0,
                    },
                    {
                        "timestamp": current_timestamp,
                        "event_name": "user",
                        "id": 1,
                        "name": "a name",
                    },
                ],
            ),
            207,
            response_payload=[
                {"event_id": any_value},
                {"error_code": 422, "error_message": any_value},
                {"error_code": 429, "error_message": any_value},
            ],
        )

        expected_call_count = 3
        assert metrics_sender.send_metric.call_count == expected_call_count
        api_response_metrics = metrics_sender.send_metric.call_args_list[
            expected_call_count - 1
        ].args[0]
        assert api_response_metrics == {
            "201": (1, "Count"),
            "429": (1, "Count"),
            "422": (1, "Count"),
            "total": (3, "Count"),
            # TODO test extra_fields metric value
        }


def test_send_events_allow_extra_fields(
    mocker, secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            # "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                # disable aggregation
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )

    kinesis_response = {
        "FailedRecordCount": 0,
        "Records": [
            {
                "SequenceNumber": "string",
                "ShardId": "string",
            },
        ],
        "EncryptionType": "NONE",
        # this payload is not complete
        "ResponseMetadata": {"RetryAttempts": 0},
    }
    kinesis_client_mock = KinesisClientMock(kinesis_response)
    mocker.spy(kinesis_client_mock, "put_records")

    mocker.patch(
        "api.v1.endpoints.boto_clients.get_kinesis_client",
        return_value=kinesis_client_mock,
    )

    class Person(TelemetryModel):
        event_name = "person"
        name: str

    save_telemetry_model(model_store, Person)

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "name": "a name",
                    "unknown_field": "a name",
                }
            ],
        ),
        422,
        422,
        event_error_message=[
            {
                "location": ["unknown_field"],
                "message": "extra fields not permitted",
                "type": "value_error.extra",
            },
        ],
    )

    kinesis_client_mock.put_records.assert_not_called()

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            # "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                # disable aggregation
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": True},
        },
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "name": "a name",
                    "unknown_extra_field": "a name",
                },
            ],
        ),
    )

    kinesis_client_mock.put_records.assert_called_once()
    assert get_last_kinesis_call(kinesis_client_mock) == {
        "timestamp": current_timestamp,
        "ingest_timestamp": any_value,
        "event_id": any_value,
        "event_name": "person",
        "version": "vvv",
        "name": "a name",
        "extra_fields": json.dumps(
            {"unknown_extra_field": "a name"}, separators=(",", ":")
        ),
    }


def test_send_events_validation_error(
    secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    class Animal(TelemetryModel):
        event_name = "animal"
        id: int
        name: str

    save_telemetry_model(model_store, Person, Animal)

    # invalid json
    response = client.post("/v1/events", content="{not json")
    event_response_assertions(
        response,
        422,
        response_payload={
            "detail": [
                {
                    "location": ["body", 1],
                    "message": "Expecting property name enclosed in double quotes: line 1 column 2 (char 1)",
                    "type": "value_error.jsondecode",
                    "context": {
                        "msg": "Expecting property name enclosed in double quotes",
                        "doc": "{not json",
                        "pos": 1,
                        "lineno": 1,
                        "colno": 2,
                    },
                }
            ]
        },
    )

    # json string (not a list)
    response = client.post("/v1/events", content='"not json"')
    event_response_assertions(
        response,
        422,
        response_payload={
            "detail": "Events payload should be a list, not <class 'str'>"
        },
    )

    # list of string (not a list of dicts)
    response = client.post("/v1/events", content='["a string"]')
    event_response_assertions(
        response,
        422,
        422,
        event_error_message="Event should be a dict, not <class 'str'>",
    )

    # timestamp is mandatory
    response = client.post(
        "/v1/events", json=[{"id": 1, "event_name": "animal", "name": "a name"}]
    )
    event_response_assertions(
        response,
        422,
        422,
        event_error_message=[
            {
                "location": ["timestamp"],
                "message": "field required",
                "type": "value_error.missing",
            }
        ],
    )

    # event_name is mandatory
    response = client.post("/v1/events", json=[{"id": 1, "name": "a name"}])
    event_response_assertions(
        response, 422, 422, event_error_message="event_name is mandatory"
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "unknown",
                    "id": 1,
                    "name": "a name",
                }
            ],
        ),
        422,
        422,
        event_error_message="Unknown event_name 'unknown'",
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "animal",
                    "id": 1,
                    "unknown_field": "a name",
                }
            ],
        ),
        422,
        422,
        event_error_message=[
            {
                "location": ["name"],
                "message": "field required",
                "type": "value_error.missing",
            },
            {
                "location": ["unknown_field"],
                "message": "extra fields not permitted",
                "type": "value_error.extra",
            },
        ],
    )
    response = client.post(
        "/v1/events",
        json=[
            {"timestamp": current_timestamp, "event_name": "person", "id": 1},
            {
                "timestamp": current_timestamp,
                "event_name": "animal",
                "id": 1,
                "unknown_field": "a name",
            },
        ],
    )

    event_response_assertions(
        response,
        422,
        response_payload=[
            {
                "error_code": 422,
                "error_message": [
                    {
                        "location": ["name"],
                        "message": "field required",
                        "type": "value_error.missing",
                    }
                ],
            },
            {
                "error_code": 422,
                "error_message": [
                    {
                        "location": ["name"],
                        "message": "field required",
                        "type": "value_error.missing",
                    },
                    {
                        "location": ["unknown_field"],
                        "message": "extra fields not permitted",
                        "type": "value_error.extra",
                    },
                ],
            },
        ],
    )


def test_http_header_client_ip_type(
    secrets_manager_client,
    kinesis_client,
    glue_client,
    model_store,
    mocker,
    current_timestamp,
):
    create_model_response = client.post(
        "/v1/model",
        json={
            "event_name": "dynamic_fields",
            "fields": {
                "source": {
                    "type": HTTP_HEADER_CLIENT_IP_TYPE,
                    "description": "client ip from http header",
                    "default": None,
                }
            },
        },
    )
    assert create_model_response.status_code == 201, create_model_response.json()
    model_store.save_model.assert_called_once()

    kinesis_response = {
        "FailedRecordCount": 0,
        "Records": [
            {
                "SequenceNumber": "string",
                "ShardId": "string",
            },
        ],
        "EncryptionType": "NONE",
        # this payload is not complete
        "ResponseMetadata": {"RetryAttempts": 0},
    }

    kinesis_client_mock = KinesisClientMock(kinesis_response)
    mocker.spy(kinesis_client_mock, "put_records")

    mocker.patch(
        # FIXME patch does not work
        "api.v1.endpoints.boto_clients.get_kinesis_client",
        return_value=kinesis_client_mock,
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "dynamic_fields",
                },
            ],
        ),
        201,
        response_payload=[
            {"event_id": any_value},
        ],
    )

    kinesis_client_mock.put_records.assert_called_once()
    assert get_source_from_last_kinesis_call(kinesis_client_mock) is None

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "dynamic_fields",
                    "source": "192.0.0.1",
                },
            ],
        ),
        422,
        response_payload=[
            {
                "error_code": 422,
                "error_message": [
                    {
                        "location": ["source"],
                        "message": "Setting value for #http_header_client_ip fields is not allowed",
                        "type": "value_error",
                    }
                ],
            },
        ],
    )

    assert kinesis_client_mock.put_records.call_count == 1
    # giving a value is not possible, value is defined server side
    assert get_source_from_last_kinesis_call(kinesis_client_mock) is None

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "dynamic_fields",
                },
            ],
            headers={"X-Forwarded-For": "192.0.0.2"},
        ),
        201,
        response_payload=[
            {"event_id": any_value},
        ],
    )

    assert kinesis_client_mock.put_records.call_count == 2
    # second to last X-Forwarded-For value is used, since we only have one the result is still None
    assert get_source_from_last_kinesis_call(kinesis_client_mock) is None

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "dynamic_fields",
                },
            ],
            headers={"X-Forwarded-For": "192.0.0.2, 192.0.0.3"},
        ),
        201,
        response_payload=[
            {"event_id": any_value},
        ],
    )

    assert kinesis_client_mock.put_records.call_count == 3
    assert get_source_from_last_kinesis_call(kinesis_client_mock) == "192.0.0.2"

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "dynamic_fields",
                },
            ],
            headers={"X-Forwarded-For": "192.0.0.2, 192.0.0.3, 192.0.0.4"},
        ),
        201,
        response_payload=[
            {"event_id": any_value},
        ],
    )

    assert kinesis_client_mock.put_records.call_count == 4
    assert get_source_from_last_kinesis_call(kinesis_client_mock) == "192.0.0.3"


def get_last_kinesis_call(kinesis_client_mock):
    return json.loads(
        kinesis_client_mock.put_records.call_args[1]["Records"][0]["Data"].decode(
            "utf-8"
        )
    )


def get_source_from_last_kinesis_call(kinesis_client_mock):
    return get_last_kinesis_call(kinesis_client_mock)["source"]


def test_timestamp_validation(
    secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class Ping(TelemetryModel):
        event_name = "ping"
        source: str

    save_telemetry_model(model_store, Ping)

    ill_formed_timestamp = datetime.strptime(
        current_timestamp, TIMESTAMP_FORMAT
    ).strftime("%Y-%m-%d %H:%M:%S")

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": ill_formed_timestamp,
                    "event_name": "ping",
                    "source": "unit test",
                },
            ],
        ),
        422,
        422,
        [
            {
                "location": ["timestamp"],
                "message": f"time data '{ill_formed_timestamp}' does not match format '{TIMESTAMP_FORMAT}'",
                "type": "value_error",
            }
        ],
    )


def test_custom_field_timestamp_validation(
    secrets_manager_client, kinesis_client, model_store, current_timestamp, mocker
):
    class Ping(TelemetryModel):
        event_name = "ping"
        value: Optional[datetime]

    save_telemetry_model(model_store, Ping)

    ill_formed_timestamp = datetime.strptime(
        current_timestamp, TIMESTAMP_FORMAT
    ).strftime("%Y-%m %H:%M:%S")

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "ping",
                    "value": current_timestamp,
                },
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "ping",
                    "value": None,
                },
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "ping",
                    "value": ill_formed_timestamp,
                },
            ],
        ),
        422,
        422,
        [
            {
                "location": ["value"],
                "message": f"time data '{ill_formed_timestamp}' does not match format '{TIMESTAMP_FORMAT}'",
                "type": "value_error",
            }
        ],
    )

    ingest_timestamp = datetime.utcnow().strftime(TIMESTAMP_FORMAT)
    retry_put_records_spy = mocker.spy(api.v1.endpoints.events, "retry_put_records")
    mocker.patch(
        "api.v1.endpoints.events.get_utc_now",
        return_value=datetime.strptime(ingest_timestamp, TIMESTAMP_FORMAT),
    )

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "ping",
                # for backward compatibility, we allow that timestamp format
                "value": "2022-11-10T08:45:08-05:00",
            },
        ],
    )

    event_response_assertions(response)

    retry_put_records_spy.assert_called_once
    event_pushed_to_kinesis = json.loads(
        retry_put_records_spy.call_args_list[0].args[2][0].data.decode("utf-8")
    )

    assert event_pushed_to_kinesis == {
        "timestamp": current_timestamp,
        "ingest_timestamp": ingest_timestamp,
        "event_id": response.json()[0]["event_id"],
        "event_name": "ping",
        "version": "vvv",
        "value": "2022-11-10 13:45:08.000000",
    }


def test_send_events_validation_implicit_conversions_are_not_allowed(
    secrets_manager_client, kinesis_client, model_store, current_timestamp
):
    class Person(TelemetryModel):
        event_name = "person"
        id: int
        items: List[int] = Field(default=[], description="Items used during action")
        items_2: List[str] = []
        float_field: float = None

    save_telemetry_model(model_store, Person)

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 1,
                    "items": [1, 9],
                },
            ],
        )
    )

    # implicit cast from string to int should not work
    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": "1",
                    "items": ["4", "3"],
                },
            ],
        ),
        422,
        422,
        event_error_message=[
            {
                "location": ["id"],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "location": ["items", 0],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "location": ["items", 1],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
        ],
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": "definitely-not-a-number-1",
                    "items": ["definitely-not-a-number-4", "definitely-not-a-number-3"],
                },
            ],
        ),
        422,
        422,
        event_error_message=[
            {
                "location": ["id"],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "location": ["items", 0],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "location": ["items", 1],
                "message": "value is not a valid integer",
                "type": "type_error.integer",
            },
        ],
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "items_2": "a string",
                },
            ],
        ),
        422,
        422,
        event_error_message=[
            {
                "location": ["items_2"],
                "message": "value is not a valid list",
                "type": "type_error.list",
            }
        ],
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": 1.2,
                }
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": 1.0,
                }
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": 1,
                }
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": "1",
                }
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": "1.0",
                }
            ],
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "person",
                    "id": 3,
                    "float_field": "1.2",
                }
            ],
        )
    )


def test_send_events_throttled(
    secrets_manager_client, model_store, kinesis_client, mocker, current_timestamp
):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    save_telemetry_model(model_store, User)

    event = {
        "timestamp": current_timestamp,
        "event_name": "user",
        "id": 1,
        "name": "a name",
    }

    kinesis_response = {
        "FailedRecordCount": 1,
        "Records": [
            {
                "SequenceNumber": "string",
                "ShardId": "string",
            },
            {
                "ErrorCode": "ProvisionedThroughputExceededException",
                "ErrorMessage": "ProvisionedThroughputExceededException message",
            },
            {
                "SequenceNumber": "string",
                "ShardId": "string",
            },
        ],
        "EncryptionType": "NONE",
        # this payload is not complete
        "ResponseMetadata": {"RetryAttempts": 0},
    }

    kinesis_client_mock = KinesisClientMock(kinesis_response)
    mocker.spy(kinesis_client_mock, "put_records")

    mocker.patch(
        "api.v1.endpoints.boto_clients.get_kinesis_client",
        return_value=kinesis_client_mock,
    )

    event_response_assertions(
        client.post("/v1/events", json=[event, event, event]),
        207,
        response_payload=[
            {"event_id": any_value},
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
            {"event_id": any_value},
        ],
    )

    kinesis_client_mock.put_records.assert_called_once()
    model_store.get_models.assert_not_called()
    model_store.get_models_cached.assert_called_once()
    model_store.save_model.assert_called_once()

    event_response_assertions(
        client.post("/v1/events", json=[event, event, {}]),
        207,
        response_payload=[
            {"event_id": any_value},
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
            {"error_code": 422, "error_message": "event_name is mandatory"},
        ],
    )

    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
            "models_ttl_in_seconds": 0,
            "allow_event_id_override": True,
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                "aggregated_record_max_size_in_bytes": 300,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )

    kinesis_response = {
        "FailedRecordCount": 1,
        "Records": [
            {
                "ErrorCode": "ProvisionedThroughputExceededException",
                "ErrorMessage": "ProvisionedThroughputExceededException message",
            },
        ],
        "EncryptionType": "NONE",
        # this payload is not complete
        "ResponseMetadata": {"RetryAttempts": 0},
    }

    kinesis_client_mock = KinesisClientMock(kinesis_response)
    mocker.spy(kinesis_client_mock, "put_records")

    mocker.patch(
        "api.v1.endpoints.boto_clients.get_kinesis_client",
        return_value=kinesis_client_mock,
    )

    event_response_assertions(
        client.post("/v1/events", json=[event, event, event]),
        429,
        response_payload=[
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
        ],
    )


def test_override_event_id(secrets_manager_client, model_store, kinesis_client, mocker):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    save_telemetry_model(model_store, User)

    retry_put_records_spy = mocker.spy(api.v1.endpoints.events, "retry_put_records")
    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "allow_event_id_override": True,
            "models_ttl_in_seconds": 60,
            "logging": {"log_level": "DEBUG"},
            "kinesis_config": {
                "kinesis_retries_stop_after_in_seconds": 0,
                "kinesis_max_records_per_put": 500,
                "aggregated_record_max_size_in_bytes": 0,
            },
            "model_validation": {"allow_extra_fields": False},
        },
    )

    mocker.patch(
        "api.v1.endpoints.events.get_utc_now",
        return_value=datetime.strptime("2022-06-28 15:28:25.954609", TIMESTAMP_FORMAT),
    )

    ts = datetime.strptime("2022-05-10 12:34:02.123456", TIMESTAMP_FORMAT)
    event_id = "fbb3c695-5188-46ee-b988-7ffb2eed4cf6"

    event = {
        "timestamp": ts.strftime(TIMESTAMP_FORMAT),
        "event_id": event_id,
        "event_name": "user",
        "id": 1,
        "name": "a name",
    }

    event_response_assertions(client.post("/v1/events", json=[event]))
    retry_put_records_spy.assert_called_once

    event_pushed_to_kinesis = json.loads(
        retry_put_records_spy.call_args_list[0].args[2][0].data.decode("utf-8")
    )

    assert event_pushed_to_kinesis == {
        "timestamp": ts.strftime(TIMESTAMP_FORMAT),
        "ingest_timestamp": "2022-06-28 15:28:25.954609",
        "event_id": event_id,
        "event_name": "user",
        "id": 1,
        "name": "a name",
        "version": "vvv",
    }


def test_override_event_id_can_be_disabled(
    secrets_manager_client, model_store, kinesis_client, mocker
):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    save_telemetry_model(model_store, User)

    retry_put_records_spy = mocker.spy(api.v1.endpoints.events, "retry_put_records")
    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "allow_event_id_override": False,
            "models_ttl_in_seconds": 60,
            "logging": {"log_level": "DEBUG"},
            "model_validation": {"allow_extra_fields": False},
        },
    )

    ts = datetime.strptime("2022-05-10 12:34:02.123456", TIMESTAMP_FORMAT)
    event_id = "fbb3c695-5188-46ee-b988-7ffb2eed4cf6"

    event = {
        "timestamp": ts.strftime(TIMESTAMP_FORMAT),
        "event_id": event_id,
        "event_name": "user",
        "id": 1,
        "name": "a name",
    }

    event_response_assertions(
        client.post("/v1/events", json=[event]),
        422,
        422,
        event_error_message="Overriding 'event_id' must be explicitly allowed in app config",
    )
    retry_put_records_spy.assert_not_called


def test_remove_successful_records():
    records = [
        {"Data": "1"},
        {"Data": "2"},
        {"Data": "3"},
        {"Data": "4"},
        {"Data": "5"},
    ]
    remove_successful_records(
        records,
        [
            {"SequenceNumber": "11"},
            {"ErrorCode": "22"},
            {"SequenceNumber": "33"},
            {"ErrorCode": "44"},
            {"SequenceNumber": "55"},
        ],
    )

    assert records == [{"Data": "2"}, {"Data": "4"}]
