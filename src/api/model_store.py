import json
from typing import Union
# from typing_extensions import Annotated
# from pydantic import Field
from api.models import create_model_dynamically, TelemetryModel
from urllib.parse import urlparse
import boto3
import os
from cachetools import cached, TTLCache


class ModelStore():
    def save_model(self, model: TelemetryModel):
        raise NotImplementedError()

    def get_models(self):
        raise NotImplementedError()


class TelemetryModelS3ModelStore(ModelStore):
    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client('s3')
        self.get_models()

    @cached(cache=TTLCache(maxsize=10, ttl=60))
    def get_models(self):
        objects = self.client.list_objects(Bucket=self.bucket, Prefix=self.prefix, Delimiter='/').get("Contents", [])

        return [
            create_model_dynamically(self.client.get_object(Bucket=self.bucket, Key=obj['Key'])['Body'].read().decode('utf-8'))
            for obj in objects
        ]

    def save_model(self, model: TelemetryModel):
        schema = serialize_model(model)
        body = json.dumps(schema, indent=4).encode('utf-8')
        self.client.put_object(Body=body, Bucket=self.bucket, Key=f'{self.prefix}{model.__name__}.json')


class InMemoryModelStore(ModelStore):
    def __init__(self):
        self.models = []

    def get_models(self):
        return self.models

    def save_model(self, model: TelemetryModel):
        self.models.append(model)


def build_model_store(location):
    if location is None:
        return InMemoryModelStore()
    else:
        return TelemetryModelS3ModelStore(location)


def serialize_model(model: TelemetryModel):
    living_being_properties = TelemetryModel.schema()["properties"].keys()
    schema = model.schema()

    for living_being_property in living_being_properties:
        del schema["properties"][living_being_property]

    # add required properties since there's no way of passing this to a model
    required_fields = [field_name for field_name, props in schema["properties"].items() if 'default' not in props]
    schema["required"] = required_fields

    for property_values in schema['properties'].values():
        print(property_values)
        del property_values['title']

    del schema['type']
    del schema['additionalProperties']

    return schema


# A tuple will convert cleanly into a typing Union at runtime, and since this
# gets generated once at import time it's safe. Suppress Pylance's complaints.
# Future: if Python ever properly supports iterable-to-Union, use that instead.
def get_model_union(models):
    return Union[tuple(models)]  # type: ignore
    # return Annotated[Union[tuple(models)], Field(discriminator='event_name')]  # type: ignore


MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
store = build_model_store(MODEL_STORE_LOCATION)
