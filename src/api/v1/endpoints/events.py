import os
from typing import List
from fastapi import APIRouter, HTTPException, Body
import boto3
from api.model_store import store, get_model_union
from pydantic import BaseModel
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY


router = APIRouter()


FIREHOSE_STREAM_NAME = os.environ.get("FIREHOSE_STREAM_NAME")
firehose_client = boto3.client('firehose')


@router.post("/events/", status_code=201)
# async def post_events(events: List[living_being_events]):
async def post_events(body=Body(...)):
    """
    :param body: generic json
    :return:
    """
    models = store.get_models()

    if not models:
        raise HTTPException(status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail='No models are registered yet')

    # is there a more elegant way to validate List[Union[]]?
    class ModelWrapper(BaseModel):
        value: List[get_model_union(models)]

    try:
        events = ModelWrapper.parse_obj({'value': body}).value
    except ValidationError as e:
        raise HTTPException(status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail=e.errors())

    serialized_events = [event.json() for event in events]

    # TODO implement retries? The client does that for us already, but check anyway
    # TODO add monitoring
    response = firehose_client.put_record_batch(
        DeliveryStreamName=FIREHOSE_STREAM_NAME,
        Records=[{'Data': f'{serialized_event}\n'.encode("utf-8")} for serialized_event in serialized_events]
    )

    if response['FailedPutCount'] > 0:
        raise HTTPException(status_code=503, detail=f"Could not save {response['FailedPutCount']} items out of {len(events)}")

    return {'events saved': len(events)}
