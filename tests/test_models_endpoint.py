from fastapi.testclient import TestClient
from api.main import app
from api.model_store import ModelStore
import json
from tests.test_utils import patch_glue, patch_store


client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("tests/models/tim_bit.json", "r", encoding="utf-8").read()
)


def test_get_model_list(mocker):
    patch_all(mocker)

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == []

    response = client.post("/v1/model", json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get("/v1/model")
    assert response.status_code == 200
    assert response.json() == ["tim_bit"]


def test_get_model_example_event(mocker):
    patch_all(mocker)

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
    patch_all(mocker)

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
            "name": {"description": "name of timbit", "type": "string", "pii": True},
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
    }


def test_create_model(mocker):
    store = patch_all(mocker)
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
            },
            "optional_field_with_default": {
                "default": "default-value",
                "type": "string",
            },
            "optional_field_with_null_default": {"default": None, "type": "string"},
        },
    }

    store.get_models.assert_not_called()
    store.save_model.assert_called_once()


def test_create_model_field_types(mocker):
    patch_all(mocker)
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


def test_create_model_backward_compatible_changes(mocker):
    patch_all(mocker)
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


def test_delete_model(mocker):
    patch_all(mocker)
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


def test_delete_model_not_found(mocker):
    patch_all(mocker)
    response = client.delete("/v1/model/does-not-exist")
    assert response.status_code == 404, response.json()


def test_model_field_names(mocker):
    patch_all(mocker)
    response = client.post(
        "/v1/model",
        json={"event_name": "tim bit", "fields": {"name": {"type": "string"}}},
    )
    assert response.status_code == 422, response.json()
    print(response.json())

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


def patch_all(mocker) -> ModelStore:
    patch_glue(mocker)
    return patch_store(mocker)
