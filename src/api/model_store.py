import json
from api.models import serialize_store_model, TelemetryModel
from typing import Dict, List
from urllib.parse import urlparse
import boto3
import os
from cachetools import cached, TTLCache


S3_MODEL_STORE_TTL = int(os.environ.get('S3_MODEL_STORE_TTL', '60'))


class ModelStore():
    def save_model(self, model: TelemetryModel) -> None:
        raise NotImplementedError()

    def get_models(self) -> List[Dict]:
        raise NotImplementedError()


class TelemetryModelS3ModelStore(ModelStore):
    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client('s3')
        self.get_models()

    @cached(cache=TTLCache(maxsize=10, ttl=S3_MODEL_STORE_TTL))
    def get_models(self) -> List[Dict]:
        objects = self.client.list_objects(Bucket=self.bucket, Prefix=self.prefix, Delimiter='/').get("Contents", [])

        return [
            json.loads(self.client.get_object(Bucket=self.bucket, Key=obj['Key'])['Body'].read().decode('utf-8'))
            for obj in objects
        ]

    def save_model(self, model: TelemetryModel):
        schema = serialize_store_model(model)
        body = json.dumps(schema, indent=4).encode('utf-8')
        self.client.put_object(Body=body, Bucket=self.bucket, Key=f'{self.prefix}{model.__name__}.json')


class InMemoryModelStore(ModelStore):
    def __init__(self):
        self.models = []

    def get_models(self) -> List[Dict]:
        return self.models

    def save_model(self, model: TelemetryModel):
        self.models.append(serialize_store_model(model))


def build_model_store(location):
    if location is None:
        return InMemoryModelStore()
    else:
        return TelemetryModelS3ModelStore(location)


MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
store = build_model_store(MODEL_STORE_LOCATION)
