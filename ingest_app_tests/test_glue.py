from api.glue import create_or_update_glue_table
from ingest_app_tests.conftest import GLUE_TESTING_DATABASE


def test_create_or_update_glue_table(glue_client):
    response = create_or_update_glue_table(
        GLUE_TESTING_DATABASE,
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
