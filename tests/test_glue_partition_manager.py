import pytest

from glue.partition_manager import get_partition_path, get_table_name, get_partition_input, create_partitions_for_table, \
    get_partitions_to_create
from tests.conftest import GLUE_TESTING_DATABASE


FIREHOSE_FILE_KEY = "events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/dev-telemetry-4-2022-10-17-13-00-38-9d495f9a-84b3-3d4b-a021-d8378ff4914e.gz"
PARTITION_PATH = "s3://some-bucket/events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/"
EXISTING_PARTITION_PATH = PARTITION_PATH.replace("hour=13", "hour=14")
TEST_TABLE = "unit_test_table"


def test_get_partition_path():
    assert get_partition_path(
        "some-bucket",
        FIREHOSE_FILE_KEY,
        "events-partitioned/"
    ) == PARTITION_PATH

    assert get_partition_path(
        "some-bucket",
        "events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/pcdjsxvpcxvpcxvj",
        "events-partitioned/"
    ) is None


def test_get_table_name():
    assert get_table_name(FIREHOSE_FILE_KEY) == "partition_test"


def test_get_partition_input():
    assert get_partition_input(PARTITION_PATH, {
        "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
        "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
        "SerdeInfo": {}
    }) == {
        "Values": [
            "2022-10-22",
            "13",
        ],
        "StorageDescriptor": {
            "Location": PARTITION_PATH,
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {}
        }
    }
    

@pytest.fixture(scope="function")
def testing_table(glue_client):
    glue_client.create_table(
        DatabaseName=GLUE_TESTING_DATABASE,
        TableInput={
            "Name": TEST_TABLE,
            "StorageDescriptor": {
                "Location": "s3://some-bucket/events-partitioned/partition_test/v2022-10-17_12-58-37.899789/day=2022-10-22/hour=13/",
                "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
                "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
                "SerdeInfo": {}
            },
            "PartitionKeys": [
                {
                    "Name": "day",
                    "Type": "string"
                },
                {
                    "Name": "hour",
                    "Type": "string"
                }
            ]
        }
    )

    result = glue_client.batch_create_partition(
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
                    "SerdeInfo": {}
                }
            },
       ]
    )

    all_partitions = glue_client.get_partitions(
        DatabaseName=GLUE_TESTING_DATABASE,
        TableName=TEST_TABLE,
    )["Partitions"]

    yield

    glue_client.delete_table(DatabaseName=GLUE_TESTING_DATABASE, Name=TEST_TABLE)


def test_create_partitions_for_table(glue_client, testing_table):
    result = create_partitions_for_table(glue_client, GLUE_TESTING_DATABASE, TEST_TABLE, [PARTITION_PATH])
    assert "ResponseMetadata" in result


def test_get_partitions_to_create(glue_client, testing_table):
    assert get_partitions_to_create(
        glue_client, GLUE_TESTING_DATABASE, TEST_TABLE, set([EXISTING_PARTITION_PATH, PARTITION_PATH])
    ) == [PARTITION_PATH]
