import os
from typing import Union, List
from fastapi import APIRouter, HTTPException
import boto3
from api.v1.models import living_being_events


router = APIRouter()


STREAM_NAME = os.environ["STREAM_NAME"]
firehose_client = boto3.client('firehose')


@router.post("/events/", status_code=201)
def create_item(items: List[living_being_events]):
    # TODO hash PII by introspecting Model a look for pii=True

    # TODO implement retries? The client does that for us already, but check anyway
    # TODO add monitoring
    response = firehose_client.put_record_batch(
        DeliveryStreamName=STREAM_NAME,
        Records=[{'Data': f'{item.json()}\n'.encode("utf-8")} for item in items]
    )

    if response['FailedPutCount'] > 0:
        raise HTTPException(status_code=503, detail=f"Could not save {response['FailedPutCount']} items out of {len(items)}")

    # print(f'response: {type(response)}, {response}')

    return {'events saved': len(items)}
