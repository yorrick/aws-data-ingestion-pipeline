from pydantic import BaseModel, Field
from typing_extensions import Literal
from typing import Optional, Dict, List
from datetime import datetime, timezone
from uuid import uuid4
from copy import copy
from pydantic import create_model
import json
from typing import Union


# TODO store this on s3 somewhere
MODELS = [
    """
{
  "title": "Animal",
  "type": "object",
  "properties": {
    "event_name": {
      "title": "Event Name",
      "default": "animal",
      "enum": [
        "animal"
      ],
      "type": "string"
    },
    "name": {
      "title": "Name",
      "description": "Person's name",
      "minLength": 1,
      "pii": true,
      "type": "string"
    },
    "teeth": {
      "title": "Teeth",
      "type": "integer"
    }
  },
  "required": [
    "name"
  ],
  "additionalProperties": false
}
    """,
    """
{
  "title": "Person",
  "type": "object",
  "properties": {
    "event_name": {
      "title": "Event Name",
      "default": "person",
      "enum": [
        "person"
      ],
      "type": "string"
    },
    "age": {
      "title": "Age",
      "type": "integer"
    },
    "name": {
      "title": "Name",
      "description": "Person's name",
      "minLength": 1,
      "pii": true,
      "type": "string"
    }
  },
  "required": [
    "name"
  ],
  "additionalProperties": false
}    
    """,
]

tim_bit = """
{
  "title": "TimBit",
  "type": "object",
  "properties": {
    "event_name": {
      "title": "Event Name",
      "default": "tim_bit",
      "enum": [
        "tim_bit"
      ],
      "type": "string"
    },
    "size": {
      "title": "Size",
      "type": "float"
    }
  },
  "required": [
    "size"
  ],
  "additionalProperties": false
}    
    """


class LivingBeing(BaseModel):
    timestamp: datetime = Field(
        description='The UTC timestamp of the event (defaults to time this event was received)',
        default_factory=lambda: datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M:%S')
    )

    event_id: str = Field(
        description='Unique identifier for the event (defaults to a uuid)',
        default_factory=uuid4
    )

    class Config:
        extra = 'forbid'
        allow_mutation = False


class FieldModel(BaseModel):
    title: str
    description: str = Field(
        default=None
    )
    type: str


# TODO create a meta model so we can safely create models of models
class MetaModel(BaseModel):
    title: str
    type: str
    properties: Dict[str, FieldModel]
    required: List[str]
    additionalProperties: bool


# TODO once in python 3.10, use pattern matching
def to_type(string_type):
    if string_type == "string":
        return str
    elif string_type == "integer":
        return int
    elif string_type == "float":
        return float
    else:
        raise NotImplementedError()


def to_field_config(properties, required):
    type_ = to_type(properties["type"])

    if "default" in properties:
        default = properties["default"]
    elif not required:
        default = None
    else:
        default = ...

    new_properties = copy(properties)
    new_properties.pop("default", None)

    field = Field(default=default, **new_properties)
    return type_, field


def create_model_dynamically(json_str):
    schema = json.loads(json_str)

    # TODO handle nested models recursively
    print(schema)
    field_config = {field_name: to_field_config(properties, field_name in schema["required"])
                    for field_name, properties in schema["properties"].items()}
    return create_model(schema['title'], __base__=LivingBeing, **field_config)


# TODO create an ModelStore, with implementations for local (in memory) and prod (dynamo)
# create a factoey for this that chooses between both implementations depending on Settings
# A tuple will convert cleanly into a typing Union at runtime, and since this
# gets generated once at import time it's safe. Suppress Pylance's complaints.
# Future: if Python ever properly supports iterable-to-Union, use that instead.
def get_living_being_events():
    return Union[tuple(create_model_dynamically(model) for model in MODELS)]  # type: ignore


def save_model(model):
    MODELS.append(model.json())


# TODO make a unit test for this!
if __name__ == "__main__":
    class Person(LivingBeing):
        event_name: Literal['person'] = 'person'
        # name: str
        age: Optional[int] = None

        name: str = Field(
            default=...,  # Field is required
            description="Person's name",
            min_length=1,  # No empty strings
            pii=True,
        )


    class Animal(LivingBeing):
        event_name: Literal['animal'] = 'animal'
        name: str = Field(
            default=...,  # Field is required
            description="Person's name",
            min_length=1,  # No empty strings
            pii=True
        )
        teeth: Optional[int] = None

    animal_json_schema = Animal.schema_json(indent=2)

    print(animal_json_schema)
    print('--------------------')
    dynamic_model_schema = create_model_dynamically(animal_json_schema).schema()
    print(json.dumps(dynamic_model_schema, indent=2))

    assert json.loads(animal_json_schema) == dynamic_model_schema

    print(Person.schema_json(indent=2))


    print(f'TEST META MODELS================')
    obj = MetaModel.parse_obj(json.loads(MODELS[0]))
    # print(obj.dict())