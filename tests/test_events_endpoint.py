from typing import List

from fastapi.testclient import TestClient
from pydantic import Field, StrictInt

from api.main import app
from api.models import TelemetryModel
from api.v1.endpoints.events import kinesis_client, remove_successful_records
from api.model_store import InMemoryModelStore
import json


client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("tests/models/tim_bit.json", "r", encoding="utf-8").read()
)
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56, "name": "chocolate tim"}]


def test_no_model_registered(mocker):
    """When no model is registered, we cannot send anything to API"""
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch.object(store, "get_models", return_value=[])

    mocker.patch.object(
        kinesis_client, "put_records", return_value={"FailedPutCount": 0}
    )
    assert (
        client.post("/v1/events", json={"value": ["simple string"]}).status_code == 422
    )
    store.get_models.assert_called_once()
    kinesis_client.put_records.assert_not_called()


# TODO speed up this test by limiting the number of retries
def test_firehose_put_fails_service_unavailable(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    store.save_model(Person)

    mocker.patch.object(
        kinesis_client,
        "put_records",
        return_value={
            "FailedPutCount": 1,
            "Encrypted": True,
            "Records": [
                {
                    "ErrorCode": "ServiceUnavailableException",
                    "ErrorMessage": "Slow down.",
                }
            ],
            "ResponseMetadata": {"RetryAttempts": 0},
        },
    )
    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

    response = client.post(
        "/v1/events", json=[{"event_name": "person", "id": 1, "name": "toto"}]
    )
    assert response.status_code == 429
    assert response.json() == {"events_saved": 0, "failures": 1}

    store.get_models.assert_called_once()
    store.save_model.assert_called_once()


def test_send_events(mocker):
    store = InMemoryModelStore()

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store.save_model(User)
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")
    mocker.patch(
        "api.v1.endpoints.events.retry_put_records", return_value=([], 0, 0, 0)
    )

    assert (
        client.post(
            "/v1/events", json=[{"event_name": "user", "id": 1, "name": "a name"}]
        ).status_code
        == 201
    )


def test_send_events_validation_error(mocker):
    store = InMemoryModelStore()

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    class Animal(TelemetryModel):
        event_name = "animal"
        id: int
        name: str

    store.save_model(Person)
    store.save_model(Animal)
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")
    mocker.patch(
        "api.v1.endpoints.events.retry_put_records", return_value=([], 0, 0, 0)
    )

    # invalid json
    response = client.post("/v1/events", data="{not json")
    assert response.status_code == 422
    assert response.json()["detail"][0]["type"] == "value_error.jsondecode"

    # json string (not a list)
    response = client.post("/v1/events", data='"not json"')
    assert response.status_code == 422
    assert response.json() == {"detail": "Events should be a list"}

    # event_name is mandatory
    response = client.post("/v1/events", json={"id": 1, "name": "a name"})
    assert response.status_code == 422
    assert response.json() == {"detail": "Events should be a list"}

    response = client.post("/v1/events", json=[{"id": 1, "name": "a name"}])
    assert response.status_code == 422
    assert response.json() == {"detail": "event_name is mandatory"}

    response = client.post(
        "/v1/events", json=[{"event_name": "unknown", "id": 1, "name": "a name"}]
    )
    assert response.status_code == 422
    assert response.json() == {"detail": "Unknown event_name 'unknown'"}

    response = client.post(
        "/v1/events",
        json=[{"event_name": "animal", "id": 1, "unknown_field": "a name"}],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "name"],
                "msg": "field required",
                "type": "value_error.missing",
            },
            {
                "loc": ["__root__", "unknown_field"],
                "msg": "extra fields not permitted",
                "type": "value_error.extra",
            },
        ]
    }

    response = client.post(
        "/v1/events",
        json=[
            {"event_name": "person", "id": 1},
            {"event_name": "animal", "id": 1, "unknown_field": "a name"},
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "name"],
                "msg": "field required",
                "type": "value_error.missing",
            }
        ]
    }


def test_send_events_validation_implicit_conversions_are_not_allowed(mocker):
    store = InMemoryModelStore()

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        items: List[int] = Field(
            default=[],
            description='Items used during action'
        )
        items_2: List[str] = []

    store.save_model(Person)
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")
    mocker.patch(
        "api.v1.endpoints.events.retry_put_records", return_value=([], 0, 0, 0)
    )

    response = client.post(
        "/v1/events",
        json=[
            {"event_name": "person", "id": 1, "items": [1, 9]},
        ],
    )
    assert response.status_code == 201

    # implicit cast from string to int should not work
    response = client.post(
        "/v1/events",
        json=[
            {"event_name": "person", "id": "1", "items": ["4", "3"]},
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": [
                    "__root__",
                    "id"
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            },
            {
                "loc": [
                    "__root__",
                    "items",
                    0
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            },
            {
                "loc": [
                    "__root__",
                    "items",
                    1
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            }
        ]
    }

    response = client.post(
        "/v1/events",
        json=[
            {"event_name": "person", "id": "definitely-not-a-number-1", "items": ["definitely-not-a-number-4", "definitely-not-a-number-3"]},
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": [
                    "__root__",
                    "id"
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            },
            {
                "loc": [
                    "__root__",
                    "items",
                    0
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            },
            {
                "loc": [
                    "__root__",
                    "items",
                    1
                ],
                "msg": "value is not a valid integer",
                "type": "type_error.integer"
            }
        ]
    }

    response = client.post(
        "/v1/events",
        json=[
            {"event_name": "person", "id": 3, "items_2": "a string"},
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": [
                    "__root__",
                    "items_2"
                ],
                "msg": "value is not a valid list",
                "type": "type_error.list"
            }
        ]
    }


def test_send_events_throttled(mocker):
    store = InMemoryModelStore()

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store.save_model(User)
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "save_model")

    event = {"event_name": "user", "id": 1, "name": "a name"}
    mocker.patch(
        "api.v1.endpoints.events.retry_put_records", return_value=([event], 0, 0, 0)
    )

    assert client.post("/v1/events", json=[event]).status_code == 429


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
