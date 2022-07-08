import pytest
from fastapi.testclient import TestClient
from unittest import TestCase
from api.main import app
from api.model_store import InMemoryModelStore, ModelStore
import json

from tests.test_utils import patch_glue, patch_kinesis, patch_store, current_timestamp

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("tests/models/tim_bit.json", "r", encoding="utf-8").read()
)


@pytest.fixture
def tim_bit_instance(current_timestamp):
    return [
        {
            "timestamp": current_timestamp,
            "event_name": "tim_bit",
            "size": 12.56,
            "name": "chocolate tim",
        }
    ]


def test_create_model(mocker, current_timestamp, tim_bit_instance):
    store = patch_store(mocker)
    patch_kinesis(mocker)
    patch_glue(mocker)

    # we cannot send tim bit before defining tim bit model
    assert client.post("/v1/events", json=tim_bit_instance).status_code == 422

    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()
    store.save_model.assert_not_called()

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()
    testing_events = response.json()["testing_events"]

    assert response.json()["model_registered"] == {
        "event_name": "tim_bit",
        "fields": {
            "size": {"type": "float"},
            "name": {
                "description": "name of timbit",
                "type": "string",
                "pii": True,
            },
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
    }

    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()
    store.save_model.assert_called_once()

    response = client.post("/v1/events", json=tim_bit_instance)
    assert response.status_code == 201

    assert store.get_models_cached.call_count == 2
    store.save_model.assert_called_once()

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "tim_bit",
                "name": "chocolate tim",
            }
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "size"],
                "msg": "field required",
                "type": "value_error.missing",
            }
        ]
    }

    response = client.post("/v1/events", json=testing_events)
    assert response.status_code == 201, response.json()


def test_create_model_with_list_field(mocker, current_timestamp):
    store = patch_store(mocker)
    patch_kinesis(mocker)
    patch_glue(mocker)

    response = client.post(
        "/v1/model",
        json=json.loads(
            open("tests/models/falcon_action.json", "r", encoding="utf-8").read()
        ),
    )
    assert response.status_code == 201, response.json()
    store.save_model.assert_called_once()

    response = client.post(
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
    assert response.status_code == 201, response.json()
    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()


def test_create_model_with_nullable_fields(mocker, current_timestamp):
    store = patch_store(mocker)
    patch_kinesis(mocker)
    patch_glue(mocker)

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
    store.save_model.assert_called_once()

    assert (
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        ).status_code
        == 201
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

    assert (
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        ).status_code
        == 422
    )

    # default != null => not nullable
    assert (
        client.post(
            "/v1/model",
            json={
                "event_name": "tim_bit",
                "fields": {"name": {"type": "string", "default": "no name"}},
            },
        ).status_code
        == 201
    )

    assert (
        client.post(
            "/v1/events",
            json=[
                {"timestamp": current_timestamp, "event_name": "tim_bit", "name": None}
            ],
        ).status_code
        == 422
    )
