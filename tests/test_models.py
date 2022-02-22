from api.v1.models import LivingBeing, create_model_dynamically, MetaModel, FieldModel
from pydantic import Field
from typing_extensions import Literal
from typing import Optional
import json


def test_dynamic_schema_creation():
    class Animal(LivingBeing):
        event_name: Literal['animal'] = 'animal'
        name: str = Field(
            default=...,  # Field is required
            description="Person's name",
            min_length=1,  # No empty strings
            pii=True
        )
        teeth: Optional[int] = None

    # serialize Animal model definition
    animal_json_schema = Animal.schema_json(indent=2)
    dynamic_model_schema = create_model_dynamically(animal_json_schema).schema()

    assert type(dynamic_model_schema) == dict
    assert json.loads(animal_json_schema) == dynamic_model_schema


def test_meta_model_definition():
    serialized_schema = """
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
    """

    obj = MetaModel.parse_obj(json.loads(serialized_schema))

    assert obj == MetaModel(
        title='Person',
        type='object',
        properties={
            'event_name': FieldModel(
                title='Event Name',
                description=None, type='string'
            ), 'age': FieldModel(
                title='Age',
                description=None,
                type='integer'
            ), 'name': FieldModel(
                title='Name',
                description="Person's name",
                type='string'
            )
        },
        required=['name'],
        additionalProperties=False
    )
