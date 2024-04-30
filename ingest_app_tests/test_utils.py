from typing import Dict

from api.model_store import ModelStore, Model
from api.models import TelemetryModel, serialize_store_model, BaseTelemetryModel


def event_response_assertions(
    response,
    response_code: int = 201,
    event_error_code: int = None,
    event_error_message: Dict = None,
    response_payload: Dict[str, str] = None,
):
    assert (
        response.status_code == response_code
    ), f"{response.status_code} != {response_code}, {response.json()}"

    if response_payload is not None:
        assert response.json() == response_payload
    else:
        for event_response in response.json():
            if event_error_code is not None:
                assert "error_code" in event_response
                assert event_response["error_code"] == event_error_code
            else:
                assert "error_code" not in event_response
                assert "event_id" in event_response
                assert len(event_response["event_id"]) == 36

            if event_error_message is not None:
                assert (
                    event_response["error_message"] == event_error_message
                ), event_response

    return response


class KinesisClientMock(object):
    def __init__(self, put_records_payload):
        self.put_records_payload = put_records_payload

    def put_records(self, **kwargs):
        return self.put_records_payload


class AnyValue(object):
    def __eq__(self, other):
        return True


any_value = AnyValue()


def save_telemetry_model(model_store: ModelStore, *models: BaseTelemetryModel):
    for model in models:
        model_store.save_model(
            Model(
                name=model.schema()["properties"]["event_name"]["default"],
                version="vvv",
                json_schema=serialize_store_model(model),
                s3_events_location="path",
            )
        )
