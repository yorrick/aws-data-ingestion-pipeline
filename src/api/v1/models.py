from pydantic import BaseModel
from typing_extensions import Literal
from typing import Optional


class Person(BaseModel):
    event_name: Literal['person'] = 'person'
    name: str
    age: Optional[int] = None


class Animal(BaseModel):
    event_name: Literal['animal'] = 'animal'
    name: str
    teeth: Optional[int] = None
