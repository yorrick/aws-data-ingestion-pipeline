import os
from typing import List
from fastapi import APIRouter, HTTPException, Body
import boto3
from api.models import MetaModel
from api.model_store import build_model_store, get_model_union, create_model_dynamically
from pydantic import BaseModel
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY


router = APIRouter()


FIREHOSE_STREAM_NAME = os.environ["FIREHOSE_STREAM_NAME"]
firehose_client = boto3.client('firehose')

MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
model_store = build_model_store(MODEL_STORE_LOCATION)


@router.post("/model/", status_code=201)
# TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
async def register_model(model: MetaModel):
    # MetaModel is only used to validate input, then we create a model from json we get
    model_store.save_model(create_model_dynamically(model.json()))
    return {'model_registered': model}


@router.post("/events/", status_code=201)
# async def post_events(events: List[living_being_events]):
async def post_events(body=Body(...)):
    """
    :param body: generic json
    :return:
    """
    # is there a more elegant way to validate List[Union[]]?
    class ModelWrapper(BaseModel):
        value: List[get_model_union(model_store.get_models())]

    try:
        events = ModelWrapper.parse_obj({'value': body}).value
    except ValidationError as e:
        # raise RequestValidationError(e.errors(), body=body)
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
