import json

from botocore.exceptions import ClientError

from api.models import serialize_store_model, TelemetryModel
from typing import Dict, List, Tuple
from urllib.parse import urlparse
import boto3
import os


class ModelNotFoundError(Exception):
    def __init__(self, model_name):
        self.model_name = model_name

    def __str__(self):
        return repr(self.model_name)


class ModelStore:
    def save_model(self, model: TelemetryModel, s3_path: str) -> None:
        raise NotImplementedError()

    def delete_model(self, name: str) -> Tuple[Dict, str]:
        raise NotImplementedError()

    def get_model(self, name: str) -> Tuple[Dict, str]:
        raise NotImplementedError()

    def get_models(self) -> List[Tuple[Dict, str]]:
        raise NotImplementedError()


class TelemetryModelS3ModelStore(ModelStore):
    METADATA_KEY = "s3_events_location"

    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client("s3")
        # self.get_models()

    def delete_model(self, name: str) -> Tuple[Dict, str]:
        try:
            path = f"{self.prefix}{name}.json"
            s3_object = self.client.get_object(Bucket=self.bucket, Key=path)
            model = self._load_object_content(s3_object)
            self.client.delete_object(Bucket=self.bucket, Key=path)
            return model, s3_object["Metadata"].get(self.METADATA_KEY)
        except ClientError as e:
            if e.response['Error']['Code'] == 'NoSuchKey':
                raise ModelNotFoundError(name)
            else:
                raise e

    # def _get_metadata(self, key: str) -> str:
    #     return self.client.head_object(Bucket=self.bucket, Key=key)

    def get_model(self, name: str) -> Tuple[Dict, str]:
        try:
            path = f"{self.prefix}{name}.json"
            s3_object = self.client.get_object(Bucket=self.bucket, Key=path)
            return self._load_object_content(s3_object), s3_object["Metadata"].get(self.METADATA_KEY)
        except ClientError as e:
            if e.response['Error']['Code'] == 'NoSuchKey':
                raise ModelNotFoundError(name)
            else:
                raise e

    def get_models(self) -> List[Tuple[Dict, str]]:
        objects = self.client.list_objects(
            Bucket=self.bucket, Prefix=self.prefix, Delimiter="/"
        ).get("Contents", [])

        s3_objects = (self.client.get_object(Bucket=self.bucket, Key=obj["Key"]) for obj in objects)

        return [
            (self._load_object_content(s3_object), s3_object["Metadata"].get(self.METADATA_KEY))
            for s3_object in s3_objects
        ]

    @staticmethod
    def _load_object_content(s3_object):
        return json.loads(s3_object["Body"].read().decode("utf-8"))

    def save_model(self, model: TelemetryModel, s3_path: str):
        schema = serialize_store_model(model)
        body = json.dumps(schema, indent=4).encode("utf-8")
        self.client.put_object(
            Body=body,
            Bucket=self.bucket,
            Key=f"{self.prefix}{model.__name__}.json",
            Metadata={self.METADATA_KEY: s3_path}
        )


class InMemoryModelStore(ModelStore):
    def __init__(self):
        self.models = {}

    def get_model(self, name: str) -> Tuple[Dict, str]:
        if name not in self.models:
            raise ModelNotFoundError(name)
        return self.models[name]

    def delete_model(self, name: str) -> Tuple[Dict, str]:
        if name not in self.models:
            raise ModelNotFoundError(name)
        return self.models.pop(name)

    def get_models(self) -> List[Tuple[Dict, str]]:
        return self.models.values()

    def save_model(self, model: TelemetryModel, s3_path: str):
        self.models[model.__name__] = (serialize_store_model(model), s3_path)


def build_model_store(location):
    if location is None:
        return InMemoryModelStore()
    else:
        return TelemetryModelS3ModelStore(location)


MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
store = build_model_store(MODEL_STORE_LOCATION)
