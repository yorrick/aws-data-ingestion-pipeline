from unittest import mock

from api.logging_config import configure_logging
from api.metrics import MetricsSender, NoOpMetricsSender
from api.model_store import InMemoryModelStore
import pytest
from datetime import datetime
from moto import mock_glue, mock_kinesis
import boto3
import os
from api.models import TIMESTAMP_FORMAT

GLUE_TESTING_DATABASE = "testing-database"
KINESIS_TESTING_STREAM = "testing-stream"


@pytest.fixture(scope="function", autouse=True)
def aws_credentials():
    """Mocked AWS Credentials for moto."""
    with mock.patch.dict(
        os.environ,
        {
            "AWS_ACCESS_KEY_ID": "testing",
            "AWS_SECRET_ACCESS_KEY": "testing",
            "AWS_SECURITY_TOKEN": "testing",
            "AWS_SESSION_TOKEN": "testing",
            "AWS_DEFAULT_REGION": "us-east-1",
            "REGION": "us-east-1",
        },
    ):
        yield


@pytest.fixture(scope="session", autouse=True)
def configure_logging_fixture():
    configure_logging("DEBUG")


@pytest.fixture(scope="function")
def glue_client():
    with mock.patch.dict(os.environ, {"GLUE_DATABASE_NAME": GLUE_TESTING_DATABASE}):
        with mock_glue():
            client = boto3.client("glue", region_name=os.environ["AWS_DEFAULT_REGION"])
            client.create_database(DatabaseInput={"Name": GLUE_TESTING_DATABASE})
            yield client


@pytest.fixture(scope="function")
def kinesis_client():
    with mock.patch.dict(os.environ, {"KINESIS_STREAM_NAME": KINESIS_TESTING_STREAM}):
        with mock_kinesis():
            client = boto3.client(
                "kinesis", region_name=os.environ["AWS_DEFAULT_REGION"]
            )
            client.create_stream(StreamName=KINESIS_TESTING_STREAM, ShardCount=1)
            yield client


@pytest.fixture(scope="function")
def model_store(mocker):
    store = InMemoryModelStore()
    mocker.patch("api.v1.endpoints.events.store", store)
    mocker.patch("api.v1.endpoints.models.store", store)
    mocker.spy(store, "get_models")
    mocker.spy(store, "get_models_cached")
    mocker.spy(store, "save_model")

    return store


@pytest.fixture
def current_timestamp():
    return datetime.utcnow().strftime(TIMESTAMP_FORMAT)
