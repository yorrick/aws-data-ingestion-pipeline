import os
from typing import List
from fastapi import APIRouter, HTTPException, Request, Body
from fastapi.dependencies.utils import request_body_to_args
from fastapi.exceptions import RequestValidationError
import boto3
from api.v1.models import get_living_being_events, MetaModel, save_model
from pydantic import BaseModel
from pydantic.error_wrappers import ValidationError
from starlette.status import HTTP_422_UNPROCESSABLE_ENTITY


router = APIRouter()


STREAM_NAME = os.environ["STREAM_NAME"]
firehose_client = boto3.client('firehose')


@router.post("/model/", status_code=201)
async def register_model(model: MetaModel):
    # TODO use ModelStore to save serialized model on s3 (or even better in a key value store, like dynamodb + dax, interesting for the future for global tables)
    # TODO try to detect field name that could contain PII, based on current field that are flagged PII, plus a few simple rules
    save_model(model)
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
        value: List[get_living_being_events()]

    try:
        events = ModelWrapper.parse_obj({'value': body}).value
    except ValidationError as e:
        # raise RequestValidationError(e.errors(), body=body)
        raise HTTPException(status_code=HTTP_422_UNPROCESSABLE_ENTITY, detail=e.errors())

    # TODO hash PII by introspecting Model a look for pii=True

    # TODO implement retries? The client does that for us already, but check anyway
    # TODO add monitoring
    response = firehose_client.put_record_batch(
        DeliveryStreamName=STREAM_NAME,
        Records=[{'Data': f'{event.json()}\n'.encode("utf-8")} for event in events]
    )

    if response['FailedPutCount'] > 0:
        raise HTTPException(status_code=503, detail=f"Could not save {response['FailedPutCount']} items out of {len(events)}")

    return {'events saved': len(events)}
