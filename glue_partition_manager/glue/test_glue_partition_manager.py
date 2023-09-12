import os

import pytest
import json
from urllib.parse import quote
from moto import mock_glue, mock_kinesis
import boto3

from glue.partition_manager import (
    get_partition_path,
    get_table_name,
    get_partition_input,
    create_partitions_for_table,
    get_partitions_to_create,
    get_partition_values,
    get_potential_table_partitions,
    is_test_event,
)


GLUE_TESTING_DATABASE = "testing-database"
BUCKET_NAME = "some-bucket"
FIREHOSE_FILE_KEY = "events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/dev-telemetry-4-2022-10-17-13-00-38-9d495f9a-84b3-3d4b-a021-d8378ff4914e.gz"
PARTITION_PATH = f"s3://{BUCKET_NAME}/events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/"
EXISTING_PARTITION_PATH = PARTITION_PATH.replace("hour=13", "hour=14")
TEST_TABLE = "unit_test_table"
SQS_TEST_EVENT = {
    "Service": "Amazon S3",
    "Event": "s3:TestEvent",
    "Time": "2022-10-21T15:26:27.165Z",
    "Bucket": "dragon-dev-main-phxlabs-telemetry",
    "RequestId": "G74EA3M0X503AFB1",
    "HostId": "/Ru/PChvBmE4aRlAEs/U6qbqR/SwzOCHX9Gy/yppAwPSAGWklkWPF5unSC4yy7En/5ob31J2iSaGbLfRDoDHwA==",
}


def test_get_partition_path():
    assert (
        get_partition_path(BUCKET_NAME, FIREHOSE_FILE_KEY, "events-partitioned/")
        == PARTITION_PATH
    )

    assert (
        get_partition_path(
            BUCKET_NAME,
            "events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/pcdjsxvpcxvpcxvj",
            "events-partitioned/",
        )
        is None
    )


def test_get_table_name():
    assert get_table_name(FIREHOSE_FILE_KEY) == "partition_test"


def test_get_partition_values():
    assert get_partition_values(PARTITION_PATH) == ["2022-10-22", "13"]


def test_get_partition_input():
    assert get_partition_input(
        PARTITION_PATH,
        {
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {},
        },
    ) == {
        "Values": [
            "2022-10-22",
            "13",
        ],
        "StorageDescriptor": {
            "Location": PARTITION_PATH,
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {},
        },
    }


@pytest.fixture(scope="function")
def testing_table(glue_client):
    glue_client.create_table(
        DatabaseName=GLUE_TESTING_DATABASE,
        TableInput={
            "Name": TEST_TABLE,
            "StorageDescriptor": {
                "Location": "s3://some-bucket/events-partitioned/partition_test/v2022-10-17_12-58-37.899789/",
                "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
                "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
                "SerdeInfo": {},
            },
            "PartitionKeys": [
                {"Name": "day", "Type": "string"},
                {"Name": "hour", "Type": "string"},
            ],
        },
    )

    glue_client.batch_create_partition(
        DatabaseName=GLUE_TESTING_DATABASE,
        TableName=TEST_TABLE,
        PartitionInputList=[
            {
                "Values": [
                    "2022-10-22",
                    "14",
                ],
                "StorageDescriptor": {
                    "Location": EXISTING_PARTITION_PATH,
                    "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
                    "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
                    "SerdeInfo": {},
                },
            },
        ],
    )
    yield
    glue_client.delete_table(DatabaseName=GLUE_TESTING_DATABASE, Name=TEST_TABLE)


def test_create_partitions_for_table(glue_client, testing_table):
    result = create_partitions_for_table(
        glue_client, GLUE_TESTING_DATABASE, TEST_TABLE, [PARTITION_PATH]
    )
    assert "ResponseMetadata" in result


def test_get_partitions_to_create(glue_client, testing_table):
    assert get_partitions_to_create(
        glue_client,
        GLUE_TESTING_DATABASE,
        TEST_TABLE,
        set([EXISTING_PARTITION_PATH, PARTITION_PATH]),
    ) == [PARTITION_PATH, EXISTING_PARTITION_PATH]


def test_get_potential_table_partitions():
    embedded_body = create_s3_records(
        [
            create_s3_record(BUCKET_NAME, quote(FIREHOSE_FILE_KEY)),
            create_s3_record(
                BUCKET_NAME, quote(FIREHOSE_FILE_KEY.replace("hour=13", "hour=14"))
            ),
            create_s3_record(
                BUCKET_NAME,
                quote(FIREHOSE_FILE_KEY.replace("partition_test", "partition_test_2")),
            ),
        ]
    )

    s3_event = {
        "Records": [
            {
                "messageId": "8caf4c52-daf5-4267-a66b-13c5a0c83091",
                "receiptHandle": "AQEBnZLH1oZylfRrzN90sCTNXJfYKo0NowPv04fkoZALP7Is4xFlCC/OFZx3hx+OFkWKWYak2whq+fKuuIiaATdhuoYfH8luWPzWvO6degPysWbLQ4sgfzdDPexV+qdETermzhsBVUmBW61G8P0sV3ozCnz1R7Sykg671HBtgYxNa6wUT5jun+tj8U0IcLj1RuDKvdbUvgp2Kps8d8GcI92qA4P2aFl0KcnL9HgIb1KSbPHZ1nkfWlAJPwEWXvf83RKVM57/oauFJRPPPt1ytCsrn1WrEVxIG4jwadnR5Y/mnMFlJaIBtoCav/05cU7UafoZZPijLoRePvHt29Sk3nb5TMmu03eO08LLj+TsZ3oadDschV82ZEbDm/uGdgMf6Ke6/yabSofIGy0rDoUfpxQYug==",
                "body": embedded_body,
                "attributes": {
                    "ApproximateReceiveCount": "1",
                    "SentTimestamp": "1666187214393",
                    "SenderId": "AIDAJHIPRHEMV73VRJEBU",
                    "ApproximateFirstReceiveTimestamp": "1666187214399",
                },
                "messageAttributes": {},
                "md5OfBody": "a523d5c7e06041ae298cf46097af0fbe",
                "eventSource": "aws:sqs",
                "eventSourceARN": "arn:aws:sqs:us-east-1:185932304500:dev-glue_partition_manager",
                "awsRegion": "us-east-1",
            }
        ]
    }

    assert get_potential_table_partitions(s3_event, "events-partitioned/") == {
        "partition_test": set(
            [PARTITION_PATH, PARTITION_PATH.replace("hour=13", "hour=14")]
        ),
        "partition_test_2": set(
            [PARTITION_PATH.replace("partition_test", "partition_test_2")]
        ),
    }


def test_is_test_event():
    assert not is_test_event({"Records": []})
    assert is_test_event(SQS_TEST_EVENT)


def create_s3_records(records) -> str:
    return json.dumps({"Records": records})


def create_s3_record(bucket, key) -> str:
    return {"s3": {"bucket": {"name": bucket}, "object": {"key": key}}}


@pytest.fixture(scope="function")
def glue_client(aws_credentials):
    os.environ["GLUE_DATABASE_NAME"] = GLUE_TESTING_DATABASE

    with mock_glue():
        client = boto3.client("glue", region_name=os.environ["AWS_DEFAULT_REGION"])
        client.create_database(DatabaseInput={"Name": GLUE_TESTING_DATABASE})
        yield client


@pytest.fixture(scope="session")
def aws_credentials():
    """Mocked AWS Credentials for moto."""
    os.environ["AWS_ACCESS_KEY_ID"] = "testing"
    os.environ["AWS_SECRET_ACCESS_KEY"] = "testing"
    os.environ["AWS_SECURITY_TOKEN"] = "testing"
    os.environ["AWS_SESSION_TOKEN"] = "testing"
    os.environ["AWS_DEFAULT_REGION"] = "us-east-1"
    os.environ["REGION"] = "us-east-1"
