from fastapi.testclient import TestClient
from unittest import TestCase
from api.main import app
from api.models import TelemetryModel
from api.v1.endpoints.events import firehose_client, remove_successful_records
from api.model_store import InMemoryModelStore
import json


client = TestClient(app)


TIM_BIT_MODEL = json.loads(open('tests/models/tim_bit.json', 'r', encoding='utf-8').read())
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56}]


def test_no_model_registered(mocker):
    """When no model is registered, we cannot send anything to API"""
    store = InMemoryModelStore()
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch.object(store, 'get_models', return_value=[])

    mocker.patch.object(firehose_client, 'put_record_batch', return_value={'FailedPutCount': 0})
    assert client.post('/v1/events/', json={'value': ['simple string']}).status_code == 422
    store.get_models.assert_called_once()
    firehose_client.put_record_batch.assert_not_called()


def test_firehose_put_fails_service_unavailable(mocker):
    store = InMemoryModelStore()
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')

    mocker.patch.object(firehose_client, 'put_record_batch', return_value={
        'FailedPutCount': 1,
        'Encrypted': True,
        'RequestResponses': [{'ErrorCode': 'ServiceUnavailableException', 'ErrorMessage': 'Slow down.'}],
        'ResponseMetadata': {'RetryAttempts': 0}
    })
    mocker.patch('api.v1.endpoints.models.create_or_update_glue_table', return_value={
        'ResponseMetadata': {
            'HTTPStatusCode': 200
        }
    })
    
    assert client.post('/v1/model/', json=TIM_BIT_MODEL).status_code == 201
    response = client.post('/v1/events/', json=TIM_BIT_INSTANCE)
    assert response.status_code == 429
    assert response.json() == {
        'events_saved': 0,
        'failures': 1
    }

    store.get_models.assert_called_once()
    store.save_model.assert_called_once()


def test_send_events(mocker):
    store = InMemoryModelStore()

    class User(TelemetryModel):
        id: int
        name = 'Jane Doe'

    store.save_model(User)
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')
    mocker.patch('api.v1.endpoints.events.retry_put_record_batch', return_value=([], 0, 0))

    assert client.post('/v1/events/', json=[{"id": 1, "name": "a name"}]).status_code == 201


def test_send_events_throttled(mocker):
    store = InMemoryModelStore()

    class User(TelemetryModel):
        id: int
        name = 'Jane Doe'

    store.save_model(User)
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')

    event = {"id": 1, "name": "a name"}
    mocker.patch('api.v1.endpoints.events.retry_put_record_batch', return_value=([event], 0, 0))

    assert client.post('/v1/events/', json=[event]).status_code == 429


def test_get_model_list(mocker):
    store = InMemoryModelStore()
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')

    mocker.patch('api.v1.endpoints.models.create_or_update_glue_table', return_value={
        'ResponseMetadata': {
            'HTTPStatusCode': 200
        }
    })

    response = client.get('/v1/model/')
    assert response.status_code == 200
    assert response.json() == []

    response = client.post('/v1/model/', json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get('/v1/model/')
    assert response.status_code == 200
    assert response.json() == [{
        "title": "TimBit",
        "properties": {
            "event_name": {
                "default": "tim_bit",
                "type": "string",
                "items_type": None,
                "pii": False
            },
            "size": {
                "type": "number",
                "items_type": None,
                "pii": False
            },
            "name": {
                "description": "name of timbit",
                "type": "string",
                "items_type": None,
                "pii": True
            }
        },
        "required": [
            "size",
            "name"
        ]
    }]


def test_get_model(mocker):
    store = InMemoryModelStore()
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')

    mocker.patch('api.v1.endpoints.models.create_or_update_glue_table', return_value={
        'ResponseMetadata': {
            'HTTPStatusCode': 200
        }
    })

    response = client.get('/v1/model/does-not-exist')
    assert response.status_code == 404

    response = client.post('/v1/model/', json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    response = client.get('/v1/model/TimBit')
    assert response.status_code == 200
    assert response.json() == {
        "title": "TimBit",
        "properties": {
            "event_name": {
                "default": "tim_bit",
                "type": "string",
                "items_type": None,
                "pii": False
            },
            "size": {
                "type": "number",
                "items_type": None,
                "pii": False
            },
            "name": {
                "description": "name of timbit",
                "type": "string",
                "items_type": None,
                "pii": True
            }
        },
        "required": [
            "size",
            "name"
        ]
    }


def test_create_model(mocker):
    store = InMemoryModelStore()
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')
    mocker.patch('api.v1.endpoints.events.retry_put_record_batch', return_value=([], 0, 0))

    mocker.patch('api.v1.endpoints.models.create_or_update_glue_table', return_value={
        'ResponseMetadata': {
            'HTTPStatusCode': 200
        }
    })

    # we cannot send tim bit before defining tim bit model
    assert client.post('/v1/events/', json=TIM_BIT_INSTANCE).status_code == 422

    store.get_models.assert_called_once()
    store.save_model.assert_not_called()

    response = client.post('/v1/model/', json=TIM_BIT_MODEL)
    assert response.status_code == 201, response.json()

    TestCase().assertDictEqual(response.json()['model_registered'], {
        "title": "TimBit",
        "type": "object",
        "description": None,
        "properties": {
            "event_name": {
                "description": None,
                "type": "string",
                "items_type": None,
                "default": "tim_bit",
                "pii": False
            },
            "size": {
                "description": None,
                "type": "float",
                "items_type": None,
                "default": None,
                "pii": False
            },
            "name": {
                "description": "name of timbit",
                "type": "string",
                "items_type": None,
                "default": None,
                "pii": True
            }
        },
        "required": [
            "name",
            "size"
        ],
        "additionalProperties": False
    })

    store.get_models.assert_called_once()
    store.save_model.assert_called_once()

    response = client.post('/v1/events/', json=TIM_BIT_INSTANCE)
    assert response.status_code == 201

    assert store.get_models.call_count == 2
    store.save_model.assert_called_once()


def test_remove_successful_records():
    records = [{'Data': '1'}, {'Data': '2'}, {'Data': '3'}, {'Data': '4'}, {'Data': '5'}]
    remove_successful_records(
        records,
        [{'RecordId': '11'}, {'ErrorCode': '22'}, {'RecordId': '33'}, {'ErrorCode': '44'}, {'RecordId': '55'}]
    )

    assert records == [{'Data': '2'}, {'Data': '4'}]


# def test_retry_put_record_batch():
#     l = list(range(20))
#     print(l)
#     print(retry_put_record_batch(l))
#     print(l)
