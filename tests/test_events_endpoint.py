from typing import List

from fastapi.testclient import TestClient
from pydantic import Field

from api.main import app
from api.models import TelemetryModel, TIMESTAMP_FORMAT, serialize_store_model
from api.v1.endpoints.events import kinesis_client, remove_successful_records
import api.v1.endpoints.events
from api.model_store import InMemoryModelStore, Model
import json
from datetime import datetime
from tests.test_utils import current_timestamp

from tests.test_utils import patch_glue, patch_kinesis, patch_store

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
    mocker.patch.object(store, "get_models_cached", return_value=[])
    patch_kinesis(mocker)
    mocker.patch.object(
        kinesis_client, "put_records", return_value={"FailedPutCount": 0}
    )
    assert (
        client.post("/v1/events", json={"value": ["simple string"]}).status_code == 422
    )
    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()
    kinesis_client.put_records.assert_not_called()


def test_firehose_put_fails_service_unavailable(mocker, current_timestamp):
    store = patch_store(mocker)

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )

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
    patch_glue(mocker)

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "person",
                "id": 1,
                "name": "toto",
            }
        ],
    )
    assert response.status_code == 429
    assert response.json() == {"events_saved": 0, "failures": 1}

    store.get_models.assert_not_called()
    store.get_models_cached.assert_called_once()
    store.save_model.assert_called_once()


def test_send_events(mocker, current_timestamp):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store = patch_store(mocker)
    store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="path",
        )
    )
    patch_kinesis(mocker)

    assert (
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
        ).status_code
        == 201
    )


def test_send_events_validation_error(mocker, current_timestamp):
    store = patch_store(mocker)

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    class Animal(TelemetryModel):
        event_name = "animal"
        id: int
        name: str

    store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )
    store.save_model(
        Model(
            name="animal",
            version="vvv",
            json_schema=serialize_store_model(Animal),
            s3_events_location="path",
        )
    )
    patch_kinesis(mocker)

    # invalid json
    response = client.post("/v1/events", data="{not json")
    assert response.status_code == 422
    assert response.json()["detail"][0]["type"] == "value_error.jsondecode"

    # json string (not a list)
    response = client.post("/v1/events", data='"not json"')
    assert response.status_code == 422
    assert response.json() == {"detail": "Events should be a list"}

    # timestamp is mandatory
    response = client.post(
        "/v1/events", json=[{"id": 1, "event_name": "animal", "name": "a name"}]
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "timestamp"],
                "msg": "field required",
                "type": "value_error.missing",
            }
        ]
    }

    # event_name is mandatory
    response = client.post("/v1/events", json=[{"id": 1, "name": "a name"}])
    assert response.status_code == 422
    assert response.json() == {"detail": "event_name is mandatory"}

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "unknown",
                "id": 1,
                "name": "a name",
            }
        ],
    )
    assert response.status_code == 422
    assert response.json() == {"detail": "Unknown event_name 'unknown'"}

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "animal",
                "id": 1,
                "unknown_field": "a name",
            }
        ],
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
            {"timestamp": current_timestamp, "event_name": "person", "id": 1},
            {
                "timestamp": current_timestamp,
                "event_name": "animal",
                "id": 1,
                "unknown_field": "a name",
            },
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


def test_send_events_validation_implicit_conversions_are_not_allowed(
    mocker, current_timestamp
):
    store = patch_store(mocker)

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        items: List[int] = Field(default=[], description="Items used during action")
        items_2: List[str] = []
        float_field: float = None

    store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )
    patch_kinesis(mocker)

    response = client.post(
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
    assert response.status_code == 201


def test_float_type_scale_is_constrained(mocker, current_timestamp):
    store = patch_store(mocker)

    class Person(TelemetryModel):
        event_name = "test"
        float_field: float = None

    store.save_model(
        Model(
            name="test",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )
    patch_kinesis(mocker)

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "test",
                "float_field": 1.123456789,
            },
        ],
    )
    assert response.status_code == 201

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "test",
                "float_field": 1.123456789012345,
            },
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "ctx": {"decimal_places": 9},
                "loc": ["__root__", "float_field"],
                "msg": "ensure that there are no more than 9 decimal places",
                "type": "value_error.decimal.max_places",
            }
        ]
    }


def test_send_events_validation_implicit_conversions_are_not_allowed(
    mocker, current_timestamp
):
    store = patch_store(mocker)

    class Person(TelemetryModel):
        event_name = "person"
        id: int
        items: List[int] = Field(default=[], description="Items used during action")
        items_2: List[str] = []
        float_field: float = None

    store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )
    patch_kinesis(mocker)

    response = client.post(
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
    assert response.status_code == 201

    # implicit cast from string to int should not work
    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "person",
                "id": "1",
                "items": ["4", "3"],
            },
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "id"],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "loc": ["__root__", "items", 0],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "loc": ["__root__", "items", 1],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
        ]
    }

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "person",
                "id": "definitely-not-a-number-1",
                "items": ["definitely-not-a-number-4", "definitely-not-a-number-3"],
            },
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "id"],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "loc": ["__root__", "items", 0],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
            {
                "loc": ["__root__", "items", 1],
                "msg": "value is not a valid integer",
                "type": "type_error.integer",
            },
        ]
    }

    response = client.post(
        "/v1/events",
        json=[
            {
                "timestamp": current_timestamp,
                "event_name": "person",
                "id": 3,
                "items_2": "a string",
            },
        ],
    )
    assert response.status_code == 422
    assert response.json() == {
        "detail": [
            {
                "loc": ["__root__", "items_2"],
                "msg": "value is not a valid list",
                "type": "type_error.list",
            }
        ]
    }

    response = client.post(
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
    assert response.status_code == 201

    response = client.post(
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
    assert response.status_code == 201

    response = client.post(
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
    assert response.status_code == 201

    response = client.post(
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
    assert response.status_code == 201

    response = client.post(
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
    assert response.status_code == 201

    response = client.post(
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
    assert response.status_code == 201


def test_send_events_throttled(mocker, current_timestamp):
    store = patch_store(mocker)

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="path",
        )
    )

    event = {
        "timestamp": current_timestamp,
        "event_name": "user",
        "id": 1,
        "name": "a name",
    }
    patch_kinesis(mocker, ([event], 0, 0, 0))

    assert client.post("/v1/events", json=[event]).status_code == 429


def test_override_event_id(mocker):
    store = patch_store(mocker)

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="some_path",
        )
    )

    patch_kinesis(mocker, ([], 0, 0, 0))
    retry_put_records_spy = mocker.spy(api.v1.endpoints.events, "retry_put_records")
    mocker.patch("api.v1.endpoints.events.ALLOW_EVENT_ID_OVERRIDE", True)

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

    assert client.post("/v1/events", json=[event]).status_code == 201
    retry_put_records_spy.assert_called_once

    event_pushed_to_kinesis = json.loads(
        retry_put_records_spy.call_args_list[0].args[1][0]["Data"].decode("utf-8")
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


def test_override_event_id_can_be_disabled(mocker):
    store = patch_store(mocker)

    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="some_path",
        )
    )

    patch_kinesis(mocker, ([], 0, 0, 0))
    retry_put_records_spy = mocker.spy(api.v1.endpoints.events, "retry_put_records")
    mocker.patch("api.v1.endpoints.events.ALLOW_EVENT_ID_OVERRIDE", False)

    ts = datetime.strptime("2022-05-10 12:34:02.123456", TIMESTAMP_FORMAT)
    event_id = "fbb3c695-5188-46ee-b988-7ffb2eed4cf6"

    event = {
        "timestamp": ts.strftime(TIMESTAMP_FORMAT),
        "event_id": event_id,
        "event_name": "user",
        "id": 1,
        "name": "a name",
    }

    assert client.post("/v1/events", json=[event]).status_code == 422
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
