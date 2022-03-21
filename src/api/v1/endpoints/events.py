import json
import os
from typing import List
from fastapi import APIRouter, HTTPException, Body
import boto3
from api.model_store import store, get_model_union
from pydantic import BaseModel
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY
from datetime import datetime
from cachetools import cached, TTLCache
from api.models import TIMESTAMP_FORMAT

router = APIRouter()


FIREHOSE_STREAM_NAME = os.environ.get("FIREHOSE_STREAM_NAME")
firehose_client = boto3.client('firehose')


@cached(cache=TTLCache(maxsize=10, ttl=300))
def get_cached_models():
    return store.get_models()


@router.post("/events/", status_code=201)
# async def post_events(events: List[living_being_events]):
async def post_events(body=Body(...)):
    """
    :param body: generic json
    :return:
    """
    models = get_cached_models()

    if not models:
        raise HTTPException(status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail='No models are registered yet')

    # is there a more elegant way to validate List[Union[]]?
    class ModelWrapper(BaseModel):
        value: List[get_model_union(models)]

    try:
        events = ModelWrapper.parse_obj({'value': body}).value
    except ValidationError as e:
        raise HTTPException(status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail=e.errors())

    serialized_events = [json.dumps(event) for event in map(append_timestamp_value, events)]

    # TODO implement retries? The client does that for us already, but check anyway
    # TODO add monitoring
    response = firehose_client.put_record_batch(
        DeliveryStreamName=FIREHOSE_STREAM_NAME,
        Records=[{'Data': f'{serialized_event}\n'.encode("utf-8")} for serialized_event in serialized_events]
    )

    if response['FailedPutCount'] > 0:
        raise HTTPException(status_code=503, detail=f"Could not save {response['FailedPutCount']} items out of {len(events)}")

    return {'events saved': len(events)}


def append_timestamp_value(event):
    event_dict = event.dict()
    event_dict["event_id"] = str(event_dict["event_id"])
    timestamp = datetime.strptime(event_dict['timestamp'], TIMESTAMP_FORMAT)
    event_dict['year'] = timestamp.year
    event_dict['month'] = timestamp.month
    event_dict['day'] = timestamp.day
    event_dict['hour'] = timestamp.hour

    return event_dict
