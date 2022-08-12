from typing import List

from fastapi.testclient import TestClient
from pydantic import Field

from api.constants import FLOAT_MAX_DIGITS, FLOAT_DECIMAL_PLACES
from api.main import app
from api.models import TelemetryModel, TIMESTAMP_FORMAT, serialize_store_model
from api.v1.endpoints.events import remove_successful_records, CustomJSONEncoder
import api.v1.endpoints.events
from api.model_store import InMemoryModelStore, Model
import json
from datetime import datetime
from tests.test_utils import (
    event_response_assertions,
    KinesisClientMock,
    any_value,
)

client = TestClient(app)


TIM_BIT_MODEL = json.loads(
    open("tests/models/tim_bit.json", "r", encoding="utf-8").read()
)
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56, "name": "chocolate tim"}]


def test_no_model_registered(kinesis_client, mocker):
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


def test_send_events(kinesis_client, model_store, current_timestamp):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    model_store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="path",
        )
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
            ],
        )
    )


def test_send_events_validation_error(kinesis_client, model_store, current_timestamp):
    class Person(TelemetryModel):
        event_name = "person"
        id: int
        name: str

    class Animal(TelemetryModel):
        event_name = "animal"
        id: int
        name: str

    model_store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )
    model_store.save_model(
        Model(
            name="animal",
            version="vvv",
            json_schema=serialize_store_model(Animal),
            s3_events_location="path",
        )
    )

    # invalid json
    response = client.post("/v1/events", data="{not json")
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
    response = client.post("/v1/events", data='"not json"')
    event_response_assertions(
        response,
        422,
        response_payload={
            "detail": "Events payload should be a list, not <class 'str'>"
        },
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


def test_timestamp_validation(kinesis_client, model_store, current_timestamp):
    class Ping(TelemetryModel):
        event_name = "ping"
        source: str

    model_store.save_model(
        Model(
            name="ping",
            version="vvv",
            json_schema=serialize_store_model(Ping),
            s3_events_location="path",
        )
    )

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


def test_float_type_scale_is_constrained(kinesis_client, model_store, current_timestamp):
    """
    We send float values as strings in this test to be able to test huge float values that
    python cannot handle. This work because Pydantic casts the value to a float on the server
    side, because we do not use Pydantic's strict type for float.
    """
    class Person(TelemetryModel):
        event_name = "test"
        float_field: float = None

    model_store.save_model(
        Model(
            name="test",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            data=json.dumps([
                {
                    "timestamp": current_timestamp,
                    "event_name": "test",
                    "float_field": f"1.{'1' * (FLOAT_DECIMAL_PLACES)}",
                },
            ]),
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            data=json.dumps([
                {
                    "timestamp": current_timestamp,
                    "event_name": "test",
                    "float_field": f"0.{'1' * (FLOAT_MAX_DIGITS + 1)}",
                },
            ]),
        ),
        422,
        422,
        event_error_message=[
            {
                "context": {"max_digits": FLOAT_MAX_DIGITS},
                "location": ["float_field"],
                "message": f"ensure that there are no more than {FLOAT_MAX_DIGITS} digits in total",
                "type": "value_error.decimal.max_digits",
            }
        ]
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            data=json.dumps([
                {
                    "timestamp": current_timestamp,
                    "event_name": "test",
                    "float_field": f"{'1' * (FLOAT_MAX_DIGITS - FLOAT_DECIMAL_PLACES)}.0",
                },
            ]),
        )
    )

    event_response_assertions(
        client.post(
            "/v1/events",
            data=json.dumps([
                {
                    "timestamp": current_timestamp,
                    "event_name": "test",
                    "float_field": f"{'1' * (FLOAT_MAX_DIGITS - FLOAT_DECIMAL_PLACES + 1)}.0",
                },
            ]),
        ),
        422,
        422,
        event_error_message=[
            {
                "context": {"whole_digits": FLOAT_MAX_DIGITS - FLOAT_DECIMAL_PLACES},
                "location": ["float_field"],
                "message": f"ensure that there are no more than {FLOAT_MAX_DIGITS - FLOAT_DECIMAL_PLACES} digits before the decimal point",
                "type": "value_error.decimal.whole_digits",
            }
        ]
    )

    print("-------------------------------------------")
    f = str(f"{'1' * (FLOAT_MAX_DIGITS - FLOAT_DECIMAL_PLACES)}.{'1' * (FLOAT_DECIMAL_PLACES + 1)}")
    print(f)

    event_response_assertions(
        client.post(
            "/v1/events",
            data=json.dumps([
                {
                    "timestamp": current_timestamp,
                    "event_name": "test",
                    "float_field": "12345678.123456789012345678901",
                },
            ]),
        ),
        422,
        422,
        event_error_message=[
            {
                "context": {"max_digits": FLOAT_MAX_DIGITS},
                "location": ["float_field"],
                "message": f"ensure that there are no more than {FLOAT_MAX_DIGITS} digits in total",
                "type": "value_error.decimal.max_digits",
            }
        ]
    )


def test_send_events_validation_implicit_conversions_are_not_allowed(
    kinesis_client, model_store, current_timestamp
):
    class Person(TelemetryModel):
        event_name = "person"
        id: int
        items: List[int] = Field(default=[], description="Items used during action")
        items_2: List[str] = []
        float_field: float = None

    model_store.save_model(
        Model(
            name="person",
            version="vvv",
            json_schema=serialize_store_model(Person),
            s3_events_location="path",
        )
    )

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


def test_send_events_throttled(model_store, kinesis_client, mocker, current_timestamp):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    model_store.save_model(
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
        "api.v1.endpoints.events.get_kinesis_client", return_value=kinesis_client_mock
    )

    event_response_assertions(
        client.post("/v1/events", json=[event, event, event]),
        429,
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
        422,
        response_payload=[
            {"event_id": any_value},
            {"error_code": 429, "error_message": "Could not push event to Kinesis"},
            {"error_code": 422, "error_message": "event_name is mandatory"},
        ],
    )


def test_override_event_id(model_store, kinesis_client, mocker):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    model_store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="some_path",
        )
    )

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

    event_response_assertions(client.post("/v1/events", json=[event]))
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


def test_override_event_id_can_be_disabled(model_store, kinesis_client, mocker):
    class User(TelemetryModel):
        event_name = "user"
        id: int
        name = "Jane Doe"

    model_store.save_model(
        Model(
            name="user",
            version="vvv",
            json_schema=serialize_store_model(User),
            s3_events_location="some_path",
        )
    )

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
