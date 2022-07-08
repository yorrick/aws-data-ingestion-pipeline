from api.model_store import InMemoryModelStore
import pytest
from datetime import datetime

from api.models import TIMESTAMP_FORMAT


def patch_glue(mocker):
    mocker.patch(
        "api.v1.endpoints.models.create_or_update_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )

    mocker.patch(
        "api.v1.endpoints.models.delete_glue_table",
        return_value={"ResponseMetadata": {"HTTPStatusCode": 200}},
    )


def patch_kinesis(mocker, return_value=([], 0, 0, 0)):
    mocker.patch("api.v1.endpoints.events.retry_put_records", return_value=return_value)


def patch_store(mocker):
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
