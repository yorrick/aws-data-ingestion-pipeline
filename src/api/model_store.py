import json
from typing import Union
from api.models import create_model_dynamically, LivingBeing
# TODO remove smartopen dependency, it's not worth it
from urllib.parse import urlparse
import boto3


class ModelStore():
    def save_model(self, model: LivingBeing):
        raise NotImplementedError()

    def get_models(self):
        raise NotImplementedError()


class S3ModelStore(ModelStore):
    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client('s3')
        self.models = []
        self.get_models()

    def get_models(self):
        objects = self.client.list_objects(Bucket=self.bucket, Prefix=self.prefix, Delimiter='/')["Contents"]

        self.models = [
            create_model_dynamically(self.client.get_object(Bucket=self.bucket, Key=obj['Key'])['Body'].read().decode('utf-8'))
            for obj in objects
        ]

        return self.models

    def save_model(self, model: LivingBeing):
        body = model.schema_json(indent=4).encode('utf-8')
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
        return S3ModelStore(location)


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
    if models:
        return Union[tuple(models)]  # type: ignore
    else:
        # return str by default when we boot app and no model is present
        return str
