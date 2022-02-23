from api.models import LivingBeing, create_model_dynamically, MetaModel, FieldModel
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
                type='string',
                pii=True
            )
        },
        required=['name'],
        additionalProperties=False
    )


def test_pii_hash():
    # from pydantic import BaseModel, validator
    # import hashlib
    #
    # def hash_string(string):
    #     return hashlib.sha1(string.encode('utf-8')).hexdigest()
    #
    # class User(BaseModel):
    #     name: str
    #     city: str
    #     _hash_name = validator("name", allow_reuse=True)(hash_string)
    #
    # user = User.parse_obj({
    #     "name": "yorrick",
    #     "city": "montreal"
    # })
    #
    # assert user.name == "6ad8621ea4a838076a274a770fe12bd265e083bf"
    # assert user.city == "montreal"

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

    PersonModel = create_model_dynamically(serialized_schema)
    person = PersonModel.parse_obj({"name": "yorrick", "age": 8888})

    assert person.age == 8888
    assert person.name == "6ad8621ea4a838076a274a770fe12bd265e083bf"

    serialized_person = json.loads(person.json())
    assert serialized_person["name"] == "6ad8621ea4a838076a274a770fe12bd265e083bf"
    assert serialized_person["age"] == 8888
    # assert
