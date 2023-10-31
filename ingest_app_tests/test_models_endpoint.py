import os
from unittest import mock

from fastapi.testclient import TestClient
from api.main import app
import json
from botocore.exceptions import ClientError

from api.models import HTTP_HEADER_CLIENT_IP_TYPE

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("ingest_app_tests/models/tim_bit.json", "r", encoding="utf-8").read()
)


def test_model_lock(mocker, model_store, glue_client):
    mocker.patch(
        "api.config.read_from_endpoint",
        return_value={
            "model_lock": {"enabled": True},
            "logging": {"log_level": "DEBUG"},
        },
    )

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == []

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 403, response.json()


def test_create_or_update_glue_table_fails(
    secrets_manager_client, mocker, glue_client, model_store
):
    mock = mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        side_effect=Exception("some unexpected error"),
    )
    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    mock.assert_called_once()
    assert response.status_code == 503, response.json()

    mock = mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        side_effect=ClientError(error_response={}, operation_name=""),
    )
    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    mock.assert_called_once()
    assert response.status_code == 503, response.json()


def test_get_model_list(secrets_manager_client, model_store, glue_client):
    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == []

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == ["tim_bit"]


def test_get_model_example_event(secrets_manager_client, model_store, glue_client):
    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model/example/tim_bit")
    assert response.status_code == 200
    json_response = response.json()
    assert len(json_response) == 1
    assert json_response[0]["event_name"] == "tim_bit"

    response = client.get("/v1/model/example/tim_bit?n=9")
    assert response.status_code == 200
    assert len(response.json()) == 9


def test_get_model(secrets_manager_client, model_store, glue_client):
    response = client.get("/v1/model/does-not-exist")
    assert response.status_code == 404

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model/tim_bit")
    assert response.status_code == 200
    assert response.json() == {
        "event_name": "tim_bit",
        "fields": {
            "size": {
                "type": "float",
            },
            "name": {
                "description": "name of timbit",
                "type": "string",
                "pii": True,
                "data_protection": "hashing",
            },
            "hashed_name_with_salt": {
                "description": "name of timbit",
                "type": "string",
                "pii": True,
                "data_protection": "hashing_with_salt",
            },
            "hashed_names_with_salt": {
                "description": "name of timbit",
                "type": "array<string>",
                "pii": True,
                "data_protection": "hashing_with_salt",
            },
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
    }


def test_create_model(secrets_manager_client, glue_client, model_store):
    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    assert response.json().keys() == {
        "model_registered",
        "testing_events",
    }

    assert response.json()["model_registered"] == {
        "event_name": "tim_bit",
        "fields": {
            "size": {
                "type": "float",
            },
            "name": {
                "description": "name of timbit",
                "type": "string",
                "pii": True,
                "data_protection": "hashing",
            },
            "hashed_name_with_salt": {
                "description": "name of timbit",
                "type": "string",
                "pii": True,
                "data_protection": "hashing_with_salt",
            },
            "hashed_names_with_salt": {
                "description": "name of timbit",
                "type": "array<string>",
                "pii": True,
                "data_protection": "hashing_with_salt",
            },
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
    }

    model_store.get_models.assert_not_called()
    model_store.save_model.assert_called_once()


def test_create_model_field_types(secrets_manager_client, glue_client, model_store):
    model_definition = {
        "event_name": "test_event",
        "fields": {
            "timestamp_field": {"type": "timestamp"},
            "integer_field": {"type": "integer"},
            "float_field": {"type": "float"},
            "boolean_field": {"type": "boolean"},
            "string_field": {"type": "string"},
        },
    }
    response = client.post("/v1/model", json=model_definition)
    assert response.status_code == 201, response.json()
    assert response.json()["model_registered"] == model_definition


def test_create_model_backward_compatible_changes(
    secrets_manager_client, glue_client, model_store
):
    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"name": {"type": "string"}}},
    )
    assert response.status_code == 201, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {
                "name": {"type": "string"},
                "age": {"type": "integer", "default": None},
            },
        },
    )
    assert response.status_code == 201, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {"name": {"type": "string"}, "age": {"type": "integer"}},
        },
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {
                "name": {"type": "string"},
                "age": {"type": "string", "default": None},
            },
        },
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {
                "name": {"type": "string"},
                "age": {"description": "some desc", "type": "integer", "default": None},
            },
        },
    )
    assert response.status_code == 201, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "data_protection_test",
            "fields": {"name": {"type": "string", "data_protection": "hashing"}},
        },
    )
    assert response.status_code == 201, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "data_protection_test",
            "fields": {"name": {"type": "string", "data_protection": "encryption"}},
        },
    )
    assert response.status_code == 422, response.json()


def test_delete_model(secrets_manager_client, glue_client, model_store):
    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"name": {"type": "string"}}},
    )
    assert response.status_code == 201, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"name": {"type": "integer"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.delete("/v1/model/tim_bit")
    assert response.status_code == 200, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"name": {"type": "integer"}}},
    )
    assert response.status_code == 201, response.json()


def test_delete_model_not_found(glue_client, model_store):
    response = client.delete("/v1/model/does-not-exist")
    assert response.status_code == 404, response.json()


def test_model_field_names(glue_client, model_store):
    response = client.post(
        "/v1/model",
        json={"event_name": "tim bit", "fields": {"name": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"1name": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"timestamp": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"event_name": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={"event_name": "tim_bit", "fields": {"event_id": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()

    response = client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {"ingest_timestamp": {"type": "string"}},
        },
    )
    assert response.status_code == 422, response.json()


def test_default_value_for_http_header_client_ip_type(
    secrets_manager_client,
    kinesis_client,
    glue_client,
    model_store,
    mocker,
    current_timestamp,
):
    """Default value must be null/None for http_header_client_ip_type"""
    create_model_response = client.post(
        "/v1/model",
        json={
            "event_name": "dynamic_fields",
            "fields": {
                "source": {
                    "type": HTTP_HEADER_CLIENT_IP_TYPE,
                    "description": "client ip from http header",
                }
            },
        },
    )
    assert create_model_response.status_code == 201, create_model_response.json()
    model_store.save_model.assert_called_once()
    assert create_model_response.json()["model_registered"] == {
        "event_name": "dynamic_fields",
        "fields": {
            "source": {
                "description": "client ip from http header",
                "type": "#http_header_client_ip",
            },
        },
    }

    create_model_response = client.post(
        "/v1/model",
        json={
            "event_name": "dynamic_fields",
            "fields": {
                "source": {
                    "type": HTTP_HEADER_CLIENT_IP_TYPE,
                    "description": "client ip from http header",
                    "default": "192.168.0.1",
                }
            },
        },
    )
    assert create_model_response.status_code == 422, create_model_response.json()
    model_store.save_model.assert_called_once()

    assert create_model_response.json() == {
        "detail": [
            {
                "location": ["body", "fields"],
                "message": "field 'source' type is '#http_header_client_ip' so default value must be null (field cannot be required)",
                "type": "value_error",
            }
        ]
    }
