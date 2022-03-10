import json
from typing import Union
# from typing_extensions import Annotated
# from pydantic import Field
from api.models import create_model_dynamically, LivingBeing
from urllib.parse import urlparse
import boto3
import os
from copy import deepcopy


class ModelStore():
    def save_model(self, model: LivingBeing):
        raise NotImplementedError()

    def get_models(self):
        raise NotImplementedError()


class LivingBeingS3ModelStore(ModelStore):
    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client('s3')
        self.models = []
        self.get_models()

    def get_models(self):
        objects = self.client.list_objects(Bucket=self.bucket, Prefix=self.prefix, Delimiter='/').get("Contents", [])

        self.models = [
            create_model_dynamically(self.client.get_object(Bucket=self.bucket, Key=obj['Key'])['Body'].read().decode('utf-8'))
            for obj in objects
        ]

        return self.models

    def save_model(self, model: LivingBeing):
        # remove properties from parent class
        living_being_properties = LivingBeing.schema()["properties"].keys()
        schema = model.schema()

        for living_being_property in living_being_properties:
            del schema["properties"][living_being_property]

        # add required properties since there's no way of passing this to a model
        required_fields = [field_name for field_name, props in schema["properties"].items() if 'default' not in props]
        schema["required"] = required_fields

        body = json.dumps(schema, indent=4).encode('utf-8')
        self.client.put_object(Body=body, Bucket=self.bucket, Key=f'{self.prefix}{model.__name__}.json')


class InMemoryModelStore(ModelStore):
    def __init__(self):
        self.models = []

    def get_models(self):
        return self.models

    def save_model(self, model: LivingBeing):
        self.models.append(model)


def build_model_store(location):
    if location is None:
        return InMemoryModelStore()
    else:
        return LivingBeingS3ModelStore(location)


# TODO store this on s3/elasticache/dynamo somewhere
DEFAULT_MODELS = [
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


# A tuple will convert cleanly into a typing Union at runtime, and since this
# gets generated once at import time it's safe. Suppress Pylance's complaints.
# Future: if Python ever properly supports iterable-to-Union, use that instead.
def get_model_union(models):
    return Union[tuple(models)]  # type: ignore
    # return Annotated[Union[tuple(models)], Field(discriminator='event_name')]  # type: ignore


MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
store = build_model_store(MODEL_STORE_LOCATION)
