import os
from typing import Optional, Union, List
import requests
from fastapi import APIRouter
import boto3
from api.v1.models import Animal, Person


router = APIRouter()


STREAM_NAME = os.environ["STREAM_NAME"]
firehose_client = boto3.client('firehose')


@router.get("/convert/{crypto}")
def get_real_time_prices(crypto: str, currency: Optional[str] = 'USD'):
    """ Get real-time price for the selected cryptocurrency in the currency of your choice"""
    r = requests.get(f"https://min-api.cryptocompare.com/data/price?fsym={crypto}&tsyms={currency}")
    data = r.json()
    return data


@router.post("/events/")
def create_item(items: List[Union[Person, Animal]]):
    response = firehose_client.put_record_batch(
        DeliveryStreamName=STREAM_NAME,
        Records=[{'Data': f'{item.json()}\n'.encode("utf-8")} for item in items]
    )

    print(f'response: {type(response)}, {response}')

    # TODO use response in a better way
    return response
