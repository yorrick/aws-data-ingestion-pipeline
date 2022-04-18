from fastapi.testclient import TestClient
from unittest import TestCase
from api.main import app
from api.models import TelemetryModel
from api.v1.endpoints.events import firehose_client, remove_successful_records
from api.model_store import InMemoryModelStore
import json


client = TestClient(app)


TIM_BIT_MODEL = json.loads(open('tests/models/tim_bit.json', 'r', encoding='utf-8').read())
TIM_BIT_INSTANCE = [{"event_name": "tim_bit", "size": 12.56, "name": "chocolate tim"}]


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
        event_name = 'user'
        id: int
        name = 'Jane Doe'

    store.save_model(User)
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')
    mocker.patch('api.v1.endpoints.events.retry_put_record_batch', return_value=([], 0, 0))

    assert client.post('/v1/events/', json=[{"id": 1, "name": "a name"}]).status_code == 201


def test_send_events_validation_error(mocker):
    store = InMemoryModelStore()

    class Person(TelemetryModel):
        event_name = 'person'
        id: int
        name: str

    class Animal(TelemetryModel):
        event_name = 'animal'
        id: int
        name: str

    store.save_model(Person)
    store.save_model(Animal)
    mocker.patch('api.v1.endpoints.events.store', store)
    mocker.patch('api.v1.endpoints.models.store', store)
    mocker.spy(store, 'get_models')
    mocker.spy(store, 'save_model')
    mocker.patch('api.v1.endpoints.events.retry_put_record_batch', return_value=([], 0, 0))

    # event_name is mandatory
    response = client.post('/v1/events/', json={"id": 1, "name": "a name"})
    assert response.status_code == 422
    assert response.json() == {'detail': 'Events should be a list'}

    response = client.post('/v1/events/', json=[{"id": 1, "name": "a name"}])
    assert response.status_code == 422
    assert response.json() == {'detail': 'event_name is mandatory'}

    response = client.post('/v1/events/', json=[{"event_name": "animal", "id": 1, "unknown_field": "a name"}])
    assert response.status_code == 422
    assert response.json() == {'detail': [
        {
            'loc': ['__root__', 'name'],
            'msg': 'field required',
            'type': 'value_error.missing'
        }, {
            'loc': ['__root__', 'unknown_field'],
            'msg': 'extra fields not permitted',
            'type': 'value_error.extra'
        }
    ]}

    response = client.post('/v1/events/', json=[
        {"event_name": "person", "id": 1},
        {"event_name": "animal", "id": 1, "unknown_field": "a name"},
    ])
    assert response.status_code == 422
    assert response.json() == {'detail': [
        {
            'loc': ['__root__', 'name'],
            'msg': 'field required',
            'type': 'value_error.missing'
        }
    ]}


def test_send_events_throttled(mocker):
    store = InMemoryModelStore()

    class User(TelemetryModel):
        event_name = 'user'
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
        "event_name": "tim_bit",
        "properties": {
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
            "name",
            "size",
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

    response = client.get('/v1/model/tim_bit')
    assert response.status_code == 200
    assert response.json() == {
        "event_name": "tim_bit",
        "properties": {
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
            "name",
            "size",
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
        "event_name": "tim_bit",
        "properties": {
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
            "name",
            "size"
        ]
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
