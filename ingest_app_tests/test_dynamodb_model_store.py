import json
from typing import Union, Dict, List

import boto3
import pytest
from botocore.config import Config
from moto import mock_dynamodb

from api.model_store import (
    ModelNotFoundError,
    ModelStoreError,
    expression_attribute_names,
    expression_attribute_values,
    update_expression,
    to_dynamodb_dict,
    TelemetryModelDynamoDBModelStore,
    to_data_dict,
    update_items_params,
    Model,
    build_model_store,
)
from api.models import TelemetryModel, serialize_store_model

TABLE_NAME = "model_version"
REGION = "us-east-1"
mock_dynamodb = mock_dynamodb()


def test_build_dynamodb_model_store():
    store = build_model_store("some-dynamodb-table")
    assert isinstance(store, TelemetryModelDynamoDBModelStore)


def test_dynamodb_data_conversion():
    assert to_dynamodb_dict({"event_name": "ping", "version": "v2022-05-13_15-09-40"})[
        "M"
    ] == {"event_name": {"S": "ping"}, "version": {"S": "v2022-05-13_15-09-40"}}

    assert to_dynamodb_dict(
        {"source": {"type": "string", "description": "Source of Ping event"}}
    ) == {
        "M": {
            "source": {
                "M": {
                    "type": {"S": "string"},
                    "description": {"S": "Source of Ping event"},
                }
            }
        }
    }

    assert to_data_dict(
        {
            "source": {
                "M": {
                    "type": {"S": "string"},
                    "description": {"S": "Source of Ping event"},
                }
            }
        }
    ) == {"source": {"type": "string", "description": "Source of Ping event"}}


def test_dynamodb_utils():
    assert expression_attribute_names(
        {
            "version_creation_timestamp": "2022-05-13 15:09:40.125488",
            "version_alias": "latest",
        }
    ) == {
        "#version_creation_timestamp": "version_creation_timestamp",
        "#version_alias": "version_alias",
    }

    assert expression_attribute_values(
        {
            "version_creation_timestamp": "2022-05-13 15:09:40.125488",
            "version_alias": "latest",
            "json_schema": {
                "title": "ping",
                "type": "object",
                "additionalProperties": False,
            },
        }
    ) == {
        ":version_creation_timestamp": {"S": "2022-05-13 15:09:40.125488"},
        ":version_alias": {"S": "latest"},
        ":json_schema": {
            "M": {
                "title": {"S": "ping"},
                "type": {"S": "object"},
                "additionalProperties": {"BOOL": False},
            }
        },
    }

    assert (
        update_expression(
            {
                "version_creation_timestamp": "2022-05-13 15:09:40.125488",
                "version_alias": "latest",
                "json_schema": {
                    "title": "ping",
                    "type": "object",
                },
            }
        )
        == "SET #version_creation_timestamp = :version_creation_timestamp, "
        "#version_alias = :version_alias, #json_schema = :json_schema"
    )


def test_delete_model(secrets_manager_client):
    class Ping(TelemetryModel):
        event_name = "ping"
        id: int
        name: str

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)
    store.save_model(
        Model(
            name="ping",
            json_schema=serialize_store_model(Ping),
            s3_events_location="some-path",
            version="some-version-vvvv",
        )
    )

    m = store.delete_model("ping")
    assert m.name == "ping"
    assert m.s3_events_location == "some-path"
    assert m.version == "some-version-vvvv"

    with pytest.raises(ModelNotFoundError):
        store.delete_model("does-not-exist")


def test_create_model():
    class Ping(TelemetryModel):
        event_name = "ping"
        id: int
        name: str

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)
    store.save_model(
        Model(
            name="ping",
            json_schema=serialize_store_model(Ping),
            s3_events_location="some-path",
            version="some-version-vvvv",
        )
    )

    m = store.get_model("ping")
    assert m.name == "ping"
    assert m.s3_events_location == "some-path"
    assert m.version == "some-version-vvvv"


def test_update_model(current_ping_version):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-14_10-01-50", current_ping_version)
        == 200
    )

    class Ping(TelemetryModel):
        event_name = "ping"
        id: int
        name: str

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)
    store.save_model(
        Model(
            name="ping",
            json_schema=serialize_store_model(Ping),
            s3_events_location="some-path",
            version="some-version-vvvv",
        )
    )

    m = store.get_model("ping")
    assert m.name == "ping"
    assert m.s3_events_location == "some-path"
    assert m.version == "some-version-vvvv"

    store.save_model(
        Model(
            name="ping",
            json_schema=serialize_store_model(Ping),
            s3_events_location="some-path",
            version="some-version-vvvv",
        )
    )

    m = store.get_model("ping")
    assert m.name == "ping"
    assert m.s3_events_location == "some-path"
    assert m.version == "some-version-vvvv"


def test_get_current_version(
    previous_animal_version,
    previous_ping_version,
    current_ping_version,
    current_person_version,
):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(
            client, "ping", "v2022-05-13_15-09-40", previous_animal_version
        )
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-13_15-09-40", previous_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-14_10-01-50", current_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(
            client, "person", "v2022-05-14_10-01-50", current_person_version
        )
        == 200
    )

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)

    m = store.get_model("ping")
    assert m.name == "ping"
    assert m.json_schema["required"] == []

    with pytest.raises(ModelNotFoundError):
        store.get_model("animal")

    with pytest.raises(ModelNotFoundError):
        store.get_model("not-a-model")


def test_get_current_versions(
    previous_animal_version,
    previous_ping_version,
    current_ping_version,
    current_person_version,
):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(
            client, "ping", "v2022-05-13_15-09-40", previous_animal_version
        )
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-13_15-09-40", previous_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-14_10-01-50", current_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(
            client, "person", "v2022-05-14_10-01-50", current_person_version
        )
        == 200
    )

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)

    models = store.get_models()
    assert len(models) == 2
    assert sorted([v.json_schema["title"] for v in models]) == ["person", "ping"]
    ping_model = models[1]
    assert ping_model.json_schema["required"] == []


def test_get_current_versions_pagination(
    previous_animal_version,
    previous_ping_version,
    current_ping_version,
    current_person_version,
):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(
            client, "ping", "v2022-05-13_15-09-40", previous_animal_version
        )
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-13_15-09-40", previous_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-14_10-01-50", current_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(
            client, "person", "v2022-05-14_10-01-50", current_person_version
        )
        == 200
    )

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION, page_size=1)

    models = store.get_models()
    assert len(models) == 2


def test_get_current_versions_cached(
    previous_animal_version,
    previous_ping_version,
    current_ping_version,
    current_person_version,
):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(
            client, "ping", "v2022-05-13_15-09-40", previous_animal_version
        )
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-13_15-09-40", previous_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-14_10-01-50", current_ping_version)
        == 200
    )
    assert (
        save_to_dynamodb(
            client, "person", "v2022-05-14_10-01-50", current_person_version
        )
        == 200
    )

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)

    models = store.get_models_cached()
    assert len(models) == 2
    assert sorted([m.json_schema["title"] for m in models]) == ["person", "ping"]
    ping_model = models[1]
    assert ping_model.json_schema["required"] == []


def test_get_current_versions_no_models(
    previous_animal_version,
    previous_ping_version,
):
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    assert (
        save_to_dynamodb(
            client, "ping", "v2022-05-13_15-09-40", previous_animal_version
        )
        == 200
    )
    assert (
        save_to_dynamodb(client, "ping", "v2022-05-13_15-09-40", previous_ping_version)
        == 200
    )

    store = TelemetryModelDynamoDBModelStore(TABLE_NAME, REGION)

    models = store.get_models()
    assert len(models) == 0


def save_to_dynamodb(client, event_name, event_version, model):
    return client.update_item(
        Key=to_dynamodb_dict({"event_name": event_name, "version": event_version})["M"],
        TableName=TABLE_NAME,
        ReturnValues="ALL_NEW",
        **update_items_params(**model)
    )["ResponseMetadata"]["HTTPStatusCode"]


@pytest.fixture
def previous_ping_version():
    return {
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "alias": "v2022-05-13_15-09-40",
        "s3_events_location": "s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/client_performance/v2022-05-13_15-09-40/",
        "json_schema": {
            "title": "ping",
            "type": "object",
            "properties": {
                "event_name": {
                    "title": "Event Name",
                    "description": "Event discriminator",
                    "default": "ping",
                    "type": "string",
                },
                "source": {
                    "title": "Source",
                    "description": "Source of ping, like monitoring, or Github CI/CD",
                    "type": "string",
                },
            },
            "required": ["source"],
            "additionalProperties": False,
        },
    }


@pytest.fixture
def previous_animal_version():
    return {
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "alias": "v2022-05-13_15-09-40",
        "s3_events_location": "s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/client_performance/v2022-05-13_15-09-40/",
        "json_schema": {
            "title": "animal",
            "type": "object",
            "properties": {
                "event_name": {
                    "title": "Event Name",
                    "description": "Event discriminator",
                    "default": "ping",
                    "type": "string",
                },
                "name": {
                    "title": "Name",
                    "description": "Animal name",
                    "type": "string",
                },
            },
            "required": ["name"],
            "additionalProperties": False,
        },
    }


@pytest.fixture
def current_ping_version():
    return {
        "version_creation_timestamp": "2022-05-14 10:10:50.913459",
        "alias": "current",
        "s3_events_location": "s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/client_performance/v2022-05-14_10-01-50/",
        "json_schema": {
            "title": "ping",
            "type": "object",
            "properties": {
                "event_name": {
                    "title": "Event Name",
                    "description": "Event discriminator",
                    "default": "ping",
                    "type": "string",
                },
                "source": {
                    "title": "Source",
                    "description": "Source of ping, like monitoring, or Github CI/CD",
                    "type": "string",
                    "default": "Unknown",
                },
            },
            "required": [],
            "additionalProperties": False,
        },
    }


@pytest.fixture
def current_person_version():
    return {
        "version_creation_timestamp": "2022-05-14 10:10:50.913459",
        "alias": "current",
        "s3_events_location": "TODO use version?",
        "json_schema": {
            "title": "person",
            "type": "object",
            "properties": {
                "event_name": {
                    "title": "Event Name",
                    "description": "Event discriminator",
                    "default": "ping",
                    "type": "string",
                },
                "age": {
                    "title": "Ahe",
                    "description": "Age of the person",
                    "type": "integer",
                },
            },
            "required": ["age"],
            "additionalProperties": False,
        },
    }


def create_table():
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    # this must match what is defined in dynamodb.tf
    response = client.create_table(
        TableName=TABLE_NAME,
        KeySchema=[
            {"AttributeName": "event_name", "KeyType": "HASH"},
            {"AttributeName": "version", "KeyType": "RANGE"},
        ],
        AttributeDefinitions=[
            {"AttributeName": "event_name", "AttributeType": "S"},
            {"AttributeName": "version", "AttributeType": "S"},
            {"AttributeName": "alias", "AttributeType": "S"},
        ],
        GlobalSecondaryIndexes=[
            {
                "IndexName": "model_current_versions",
                "KeySchema": [
                    {"AttributeName": "alias", "KeyType": "HASH"},
                    {"AttributeName": "event_name", "KeyType": "RANGE"},
                ],
                "Projection": {"ProjectionType": "ALL"},
            }
        ],
        BillingMode="PAY_PER_REQUEST",
        TableClass="STANDARD",
    )

    assert response["ResponseMetadata"]["HTTPStatusCode"] == 200


def drop_table():
    client = boto3.client("dynamodb", config=Config(region_name=REGION))
    client.delete_table(TableName=TABLE_NAME)


def setup_function():
    mock_dynamodb.start()
    create_table()


def teardown_function():
    drop_table()
    mock_dynamodb.stop()
