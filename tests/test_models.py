from api.models import TelemetryModel, deserialize_api_model, deserialize_store_model, \
    MetaModel, MetaField, serialize_store_model, serialize_api_model
from pydantic import Field
from typing_extensions import Literal
from typing import Optional
import json
from pydantic import create_model, BaseModel, ValidationError
import pytest


def test_dynamic_schema_creation():
    class Animal(TelemetryModel):
        event_name: Literal['animal'] = 'animal'
        name: str = Field(
            default=...,  # Field is required
            description="Person's name",
            min_length=1,  # No empty strings
            pii=True
        )
        teeth: Optional[int] = None

    # serialize Animal model definition
    animal_json_schema = Animal.schema()
    dynamic_model_schema = deserialize_store_model(animal_json_schema).schema()

    assert type(dynamic_model_schema) == dict
    assert animal_json_schema == dynamic_model_schema


def test_dynamic_model_with_pii_hash():
    schema = {
      "event_name": "person",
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
          "pii": True,
          "type": "string"
        }
      },
      "required": [
        "name"
      ]
    }    

    PersonModel = deserialize_api_model(schema)
    person = PersonModel.parse_obj({"name": "yorrick", "age": 8888})

    assert person.age == 8888
    assert person.name == "6ad8621ea4a838076a274a770fe12bd265e083bf"

    serialized_person = json.loads(person.json())
    assert serialized_person["name"] == "6ad8621ea4a838076a274a770fe12bd265e083bf"
    assert serialized_person["age"] == 8888
    assert serialized_person["timestamp"] is not None
    assert len(serialized_person["event_id"]) == 36


def test_optional_fields_and_serialization():
    TestModel = deserialize_api_model({
        'event_name': 'test_model',
        'properties': {
            'optional_field_with_none_default': {
                'type': 'string',
                'default': None
            },
            'optional_field_with_default': {
                'type': 'string',
                'default': 'toto'
            },
            'mandatory_field': {
                'type': 'string'
            }
        },
        'required': ['mandatory_field']
    })

    DynamicTestModel = deserialize_store_model(serialize_store_model(TestModel))
    obj = DynamicTestModel.parse_obj({'event_name': 'test_model', 'mandatory_field': 'tata'})
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == 'toto'
    assert obj.mandatory_field == 'tata'

    with pytest.raises(ValidationError):
        DynamicTestModel.parse_obj({'event_name': 'test_model'})


def test_optional_fields_and_api_serialization():
    TestModel = deserialize_api_model({
        'event_name': 'test_model',
        'properties': {
            'optional_field_with_none_default': {
                'type': 'string',
                'default': None
            },
            'optional_field_with_default': {
                'type': 'string',
                'default': 'toto'
            },
            'mandatory_field': {
                'type': 'string'
            }
        },
        'required': ['mandatory_field']
    })

    obj = TestModel.parse_obj({'event_name': 'test_model', 'mandatory_field': 'tata'})
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == 'toto'
    assert obj.mandatory_field == 'tata'

    with pytest.raises(ValidationError):
        TestModel.parse_obj({'event_name': 'test_model'})


def test_optional_fields_and_store_serialization():
    class TestModel(TelemetryModel):
        optional_field_with_none_default: str = None
        optional_field_with_default = 'toto'
        mandatory_field: str

    obj = TestModel.parse_obj({'event_name': 'test_model', 'mandatory_field': 'tata'})
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == 'toto'
    assert obj.mandatory_field == 'tata'

    with pytest.raises(ValidationError):
        TestModel.parse_obj({'event_name': 'test_model'})

    serialized_model = serialize_store_model(TestModel)
    assert serialized_model == {
      'title': 'TestModel',
      'type': 'object',
      'properties': {
        'event_name': {
          'title': 'Event Name',
          'description': 'type of event, used as discriminator',
          'type': 'string'
        },
        'optional_field_with_none_default': {
          'title': 'Optional Field With None Default',
          'type': 'string'
        },
        'mandatory_field': {
          'title': 'Mandatory Field',
          'type': 'string'
        },
        'optional_field_with_default': {
          'title': 'Optional Field With Default',
          'default': 'toto',
          'type': 'string'
        }
      },
      'required': [
        'event_name',
        'mandatory_field',
      ],
      'additionalProperties': False
    }

    DynamicTestModel = deserialize_store_model(serialized_model)
    obj = DynamicTestModel.parse_obj({'event_name': 'test_model', 'mandatory_field': 'tata'})
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == 'toto'
    assert obj.mandatory_field == 'tata'

    with pytest.raises(ValidationError):
        DynamicTestModel.parse_obj({'event_name': 'test_model'})


# def test_deserialize_store_model_with_lists():
#     store_model = {
#       "title": "falcon_action",
#       "type": "object",
#       "properties": {
#         "event_name": {
#           "title": "Event Name",
#           "default": "falcon_action",
#           "type": "string"
#         },
#         "items_used": {
#           "title": "Items Used",
#           "description": "Items used during action",
#           "default": [],
#           "type": "array",
#           "items": {
#             "type": "integer"
#           }
#         },
#         "loot_gained": {
#           "title": "Loot Gained",
#           "description": "Items dropped by POI",
#           "default": [],
#           "type": "array",
#           "items": {
#             "type": "string"
#           }
#         }
#       },
#       "required": [],
#       "additionalProperties": False
#     }
#
#     PydanticModel = deserialize_store_model(store_model)
#     assert PydanticModel.schema() == {}


# def test_optional_fields_in_static_model():
#     class TestModel(BaseModel):
#         optional_field_with_none_default: str = None
#         optional_field_with_default = 'toto'
#         mandatory_field: str
#
#     obj = TestModel.parse_obj({'mandatory_field': 'tata'})
#     assert obj.optional_field_with_none_default is None
#     assert obj.optional_field_with_default == 'toto'
#     assert obj.mandatory_field == 'tata'
#
#
# def test_optional_fields_in_dynamic_model():
#     field_config = {
#         'optional_field_with_none_default': (str, Field(default=None)),
#         'optional_field_with_default': (str, Field(default='toto')),
#         'mandatory_field': (str, Field())
#     }
#     # field_config = {
#     #     'optional_field_with_none_default': (str, Field(default_factory=lambda : None)),
#     #     'optional_field_with_default': (str, Field(default_factory=lambda : 'toto'))
#     # }
#     TestModel = create_model('test', **field_config)
#
#     obj = TestModel.parse_obj({'mandatory_field': 'tata'})
#     assert obj.optional_field_with_none_default is None
#     assert obj.optional_field_with_default == 'toto'
#     assert obj.mandatory_field == 'tata'
