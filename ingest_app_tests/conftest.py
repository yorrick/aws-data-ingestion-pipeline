import json
from unittest import mock

from api.kms import KMSDataKey
from api.logging_config import configure_logging
from api.metrics import MetricsSender, NoOpMetricsSender
from api.model_store import InMemoryModelStore
import pytest
from datetime import datetime
from moto import mock_glue, mock_kinesis, mock_secretsmanager
import boto3
import os
from api.models import TIMESTAMP_FORMAT

GLUE_TESTING_DATABASE = "testing-database"
KINESIS_TESTING_STREAM = "testing-stream"
SECRETS_MANAGER_TESTING_SECRET_ARN = "testing-secret-arn"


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


@pytest.fixture(scope="session", autouse=True)
def get_kms_data_key_mock():
    kms_data_key = KMSDataKey(
        encrypted=b"AQIDAHik8lwQCs0x+saDZMQiqX4qBzA8rULvhRcGOmlM/4r8pwHLOmfIyGXzyjA4wJKnov1iAAAAfjB8BgkqhkiG9w0BBwagbzBtAgEAMGgGCSqGSIb3DQEHATAeBglghkgBZQMEAS4wEQQM71std1NQj28B0KhJAgEQgDuiJh5bQGVUozpTaFeN/G76YOnbj5GKp9pFrGLKbv/crpr1Hg+m4eUpDt4u1ayqNgTn/XBTebbTBVUTMA==",
        plaintext=b"cIi6KuGE/fKCgykBZhOHQnIE9w9gZZ5STP1gkrM6AkY=",
    )

    with mock.patch(
        "api.v1.endpoints.events.get_kms_data_key", return_value=kms_data_key
    ):
        yield kms_data_key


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
def secrets_manager_client():
    with mock.patch.dict(
        os.environ, {"HASH_SALT_SECRET_ARN": SECRETS_MANAGER_TESTING_SECRET_ARN}
    ):
        with mock_secretsmanager():
            client = boto3.client(
                "secretsmanager", region_name=os.environ["AWS_DEFAULT_REGION"]
            )
            client.create_secret(
                Name=SECRETS_MANAGER_TESTING_SECRET_ARN,
                SecretString=json.dumps({}),
            )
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
