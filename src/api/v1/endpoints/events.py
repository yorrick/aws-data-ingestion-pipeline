from fastapi import APIRouter
from typing import Optional
import requests
from fastapi import APIRouter
from pydantic import BaseModel
from typing_extensions import Literal


router = APIRouter()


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


@router.post("/events/")
def create_item(item: Person):
    return item
