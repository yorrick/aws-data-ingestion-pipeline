from datetime import datetime

import pytest
from fastapi.testclient import TestClient
from api.main import app

import json

from api.models import TIMESTAMP_FORMAT
from ingest_app_tests.test_utils import (
    event_response_assertions,
)

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("ingest_app_tests/models/tim_bit.json", "r", encoding="utf-8").read()
)


@pytest.fixture
def tim_bit_instance(current_timestamp):
    return [
        {
            "timestamp": current_timestamp,
            "event_name": "tim_bit",
            "size": 12.56,
            "name": "chocolate tim",
            "hashed_name_with_salt": "chocolate tim",
            "hashed_names_with_salt": ["chocolate tim", "vanilla tim"],
        }
    ]


def test_create_model(
    secrets_manager_client,
    kinesis_client,
    glue_client,
    model_store,
    current_timestamp,
    tim_bit_instance,
):
    # we cannot send tim bit before defining tim bit model
    event_response_assertions(
        client.post("/v1/events", json=tim_bit_instance), 422, 422
    )

    model_store.get_models.assert_not_called()
    model_store.get_models_cached.assert_called_once()
    model_store.save_model.assert_not_called()

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()
    testing_events = response.json()["testing_events"]

    assert response.json()["model_registered"] == {
        "event_name": "tim_bit",
        "fields": {
            "size": {"type": "float"},
            "name": {
                "data_protection": "hashing",
                "description": "name of timbit",
                "type": "string",
                "pii": True,
            },
            "hashed_name_with_salt": {
                "data_protection": "hashing_with_salt",
                "description": "name of timbit",
                "type": "string",
                "pii": True,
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
    model_store.get_models_cached.assert_called_once()
    model_store.save_model.assert_called_once()

    event_response_assertions(client.post("/v1/events", json=tim_bit_instance), 201)

    assert model_store.get_models_cached.call_count == 2
    model_store.save_model.assert_called_once()

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "tim_bit",
                    "name": "chocolate tim",
                    "hashed_name_with_salt": "chocolate tim",
                    "hashed_names_with_salt": ["chocolate tim"],
                }
            ],
        ),
        422,
        event_error_code=422,
        event_error_message=[
            {
                "location": ["size"],
                "message": "field required",
                "type": "value_error.missing",
            }
        ],
    )

    event_response_assertions(client.post("/v1/events", json=testing_events))


def test_create_model_with_custom_timestamp(
    secrets_manager_client, kinesis_client, glue_client, model_store, current_timestamp
):
    response = client.post(
        "/v1/model",
        json={
            "event_name": "test_custom_timestamp",
            "fields": {
                "value": {"type": "timestamp"},
                "array_value": {
                    "type": "array<timestamp>",
                },
                "other_value": {"type": "string"},
            },
        },
    )

    assert response.status_code == 201, response.json()
    testing_events = response.json()["testing_events"]

    assert response.json()["model_registered"] == {
        "event_name": "test_custom_timestamp",
        "fields": {
            "value": {"type": "timestamp"},
            "array_value": {"type": "array<timestamp>"},
            "other_value": {"type": "string"},
        },
    }

    for testing_event in testing_events:
        datetime.strptime(testing_event["value"], TIMESTAMP_FORMAT)

    event_response_assertions(client.post("/v1/events", json=testing_events))


def test_create_model_with_list_field(
    secrets_manager_client, kinesis_client, glue_client, model_store, current_timestamp
):
    response = client.post(
        "/v1/model",
        json=json.loads(
            open(
                "ingest_app_tests/models/falcon_action.json", "r", encoding="utf-8"
            ).read()
        ),
    )
    assert response.status_code == 201, response.json()
    model_store.save_model.assert_called_once()

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {
                    "timestamp": current_timestamp,
                    "event_name": "falcon_action",
                    "server_id": "dBXBnSlUunfGlAqqBulrMsTCw",
                    "session_id": "uwvizDPyUOTXuxqnAMMp",
                    "player_id": "iGcQQoCVwgWCeUsVhtdKQOiCGpMWvOH",
                    "action_name": "\u00a5",
                    "action_result": "\u00fc\udb85\udf15\u0001\udad4\udc855\udbc5\udc1b\uda7a\uddc4\u0006\u0006\u0098\u00dc0\u009c3\u00e0I\ud991\udd15\u00fb\u0015%\ud86d\udd21\u00a7\u0003\u008ff\u00faJ\u00a9_\u00ec",
                    "poi_id": None,
                    "poi_name": None,
                    "currency_used": None,
                    "items_used": [1, 9],
                    "loot_gained": ["item3"],
                }
            ],
        )
    )

    model_store.get_models.assert_not_called()
    model_store.get_models_cached.assert_called_once()


def test_create_model_with_nullable_fields(
    secrets_manager_client, kinesis_client, glue_client, model_store, current_timestamp
):
    # default None => nullable
    assert (
        client.post(
            "/v1/model",
            json={
                "event_name": "tim_bit",
                "fields": {"name": {"type": "string", "default": None}},
            },
        ).status_code
        == 201
    )
    model_store.save_model.assert_called_once()

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        )
    )

    assert client.delete("/v1/model/tim_bit").status_code == 200

    # no default => not nullable
    assert (
        client.post(
            "/v1/model",
            json={"event_name": "tim_bit", "fields": {"name": {"type": "string"}}},
        ).status_code
        == 201
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        ),
        422,
        422,
    )

    # default != null => not nullable
    client.post(
        "/v1/model",
        json={
            "event_name": "tim_bit",
            "fields": {"name": {"type": "string", "default": "no name"}},
        },
    ).status_code == 201

    event_response_assertions(
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        ),
        422,
        422,
    )
