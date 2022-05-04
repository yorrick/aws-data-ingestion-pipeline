from fastapi.testclient import TestClient
from unittest import TestCase
from api.main import app
from api.model_store import InMemoryModelStore
import json

from api.models import TelemetryModel

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("tests/models/tim_bit.json", "r", encoding="utf-8").read()
)
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56, "name": "chocolate tim"}]


def test_get_model_list(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")

    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == []

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == [
        {
            "event_name": "tim_bit",
            "properties": {
                "size": {
                    "type": "number",
                },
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
            "required": [
                "size",
                "name",
            ],
        }
    ]


def test_get_model_example_event(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")

    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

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


def test_get_model(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")

    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

    response = client.get("/v1/model/does-not-exist")
    assert response.status_code == 404

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model/tim_bit")
    assert response.status_code == 200
    assert response.json() == {
        "event_name": "tim_bit",
        "properties": {
            "size": {
                "type": "number",
            },
            "name": {"description": "name of timbit", "type": "string", "pii": True},
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
        "required": [
            "size",
            "name",
        ],
    }


def test_create_model(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")
    mocker.patch(
        "api.v1.endpoints.events.retry_put_records", return_value=([], 0, 0, 0)
    )

    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    assert response.json().keys() == {
        "model_registered",
        "testing_events",
        "link_to_unreal_plugin_auto_generated_code",
    }

    TestCase().assertDictEqual(
        response.json()["model_registered"],
        {
            "event_name": "tim_bit",
            "properties": {
                "size": {
                    "type": "number",
                },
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
            "required": [
                "size",
                "name",
            ],
        },
    )

    store.get_models.assert_not_called()
    store.save_model.assert_called_once()
