import pytest
from api.glue import create_or_update_glue_table
from moto import mock_glue
import os
import boto3


def test_create_or_update_glue_table(client):
    response = create_or_update_glue_table(
        "some-db-name",
        "some-table-name",
        "some-s3-path",
        {
            "fields": {
                "event_name": {
                    "type": "string",
                },
            }
        },
    )

    assert response["ResponseMetadata"]["HTTPStatusCode"] == 200


@pytest.fixture(scope="function")
def aws_credentials():
    """Mocked AWS Credentials for moto."""
    os.environ["AWS_ACCESS_KEY_ID"] = "testing"
    os.environ["AWS_SECRET_ACCESS_KEY"] = "testing"
    os.environ["AWS_SECURITY_TOKEN"] = "testing"
    os.environ["AWS_SESSION_TOKEN"] = "testing"
    os.environ["AWS_DEFAULT_REGION"] = "us-east-1"


@pytest.fixture(scope="function")
def client(aws_credentials):
    with mock_glue():
        client = boto3.client("glue", region_name="us-east-1")
        client.create_database(DatabaseInput={"Name": "some-db-name"})
        yield client
