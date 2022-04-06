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
from api.models import TIMESTAMP_FORMAT
from botocore.config import Config
from api.logging_config import *
from timeit import default_timer


router = APIRouter()


FIREHOSE_STREAM_NAME = os.environ.get("FIREHOSE_STREAM_NAME")
REGION = os.environ.get("REGION")
logger = logging.getLogger('events')


config = Config(
    region_name=REGION,
    retries={
        'max_attempts': 20,
        'mode': 'standard'
    }
)
firehose_client = boto3.client('firehose', config=config)


@router.post("/events/", status_code=201)
async def post_events(body=Body(...)):
    """
    :param body: generic json
    :return:
    """
    logger.debug('Receiving events payload')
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

    logger.debug('Parsed events', extra={'count': len(events)})
    serialized_events = [json.dumps(event) for event in map(append_timestamp_value, events)]

    start = default_timer()
    response = firehose_client.put_record_batch(
        DeliveryStreamName=FIREHOSE_STREAM_NAME,
        Records=[{'Data': f'{serialized_event}\n'.encode("utf-8")} for serialized_event in serialized_events]
    )
    end = default_timer()

    if response['FailedPutCount'] > 0:
        logger.warning("Could not push events to Firehose", extra={
            "failures": response['FailedPutCount'],
            "total": len(events),
            "response": str(response)
        })
        raise HTTPException(status_code=503, detail=f"Could push records to Firehose ({response['FailedPutCount']} failures out of {len(events)})")

    logger.info('Pushed events to Firehose', extra={
        'retry_attempts': response['ResponseMetadata']['RetryAttempts'],
        'events_pushed': len(events),
        'firehose_put_record_batch_in_seconds': end - start
    })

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
