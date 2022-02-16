import os
from typing import Optional
from typing import Union
import requests
from fastapi import APIRouter
from pydantic import BaseModel
from typing_extensions import Literal
import boto3


router = APIRouter()


STREAM_NAME = os.environ["STREAM_NAME"]
firehose_client = boto3.client('firehose')


@router.get("/convert/{crypto}")
def get_real_time_prices(crypto: str, currency: Optional[str] = 'USD'):
    """ Get real-time price for the selected cryptocurrency in the currency of your choice"""
    r = requests.get(f"https://min-api.cryptocompare.com/data/price?fsym={crypto}&tsyms={currency}")
    data = r.json()

    # data = {
    #     "USD": 3077.2
    # }

    return data


class Person(BaseModel):
    event_name: Literal['person'] = 'person'
    name: str
    age: Optional[int] = None


class Animal(BaseModel):
    event_name: Literal['animal'] = 'animal'
    name: str
    age: Optional[int] = None


@router.post("/events/")
def create_item(item: Union[Person, Animal]):
    # TODO use logging
    print(f'item: {type(item)}, {item}')

    response = firehose_client.put_record(
        DeliveryStreamName=STREAM_NAME,
        Record={
            'Data': f'{item.json()}\n'.encode("utf-8")
        }
    )

    print(f'response: {type(response)}, {response}')

    # TODO use response in a better way
    return response
