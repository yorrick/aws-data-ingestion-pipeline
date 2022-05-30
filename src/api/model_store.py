import json

from botocore.config import Config
from botocore.exceptions import ClientError

from api.models import serialize_store_model, TelemetryModel, TIMESTAMP_FORMAT
from typing import Dict, List, Tuple, Union
from urllib.parse import urlparse
import boto3
from datetime import datetime
import os
from dataclasses import dataclass


# TODO
#  - create a dataclass for models, so return types of store methods can be that dataclass instead of tuples


@dataclass
class Model:
    """Class for keeping track of an item in inventory."""
    name: str
    version: str
    s3_events_location: str
    json_schema: Dict
    # version_creation_timestamp: datetime


class ModelNotFoundError(Exception):
    def __init__(self, model_name):
        self.model_name = model_name

    def __str__(self):
        return repr(self.model_name)


class ConcurrentUpdateError(Exception):
    def __init__(self, item):
        self.item = item

    def __str__(self):
        return repr(self.item)


class ModelStoreError(Exception):
    def __init__(self, message):
        self.message = message

    def __str__(self):
        return repr(self.message)


class ModelStore:
    def save_model(self, model: Model) -> None:
        raise NotImplementedError()

    def delete_model(self, name: str) -> Model:
        raise NotImplementedError()

    def get_model(self, name: str) -> Model:
        raise NotImplementedError()

    def get_models(self) -> List[Model]:
        raise NotImplementedError()

    def get_models_cached(self) -> List[Model]:
        raise NotImplementedError()


class TelemetryModelS3ModelStore(ModelStore):
    METADATA_KEY = "s3_events_location"
    VERSION_KEY = "version"
    ALIAS_KEY = "alias"

    def __init__(self, location):
        url = urlparse(location)
        self.bucket = url.hostname
        self.prefix = f"{url.path.strip('/')}/"
        self.client = boto3.client("s3")
        # self.get_models()

    def delete_model(self, name: str) -> Model:
        try:
            path = f"{self.prefix}{name}.json"
            s3_object = self.client.get_object(Bucket=self.bucket, Key=path)
            self.client.delete_object(Bucket=self.bucket, Key=path)
            return Model(
                json_schema=self._load_object_content(s3_object),
                s3_events_location=s3_object["Metadata"].get(self.METADATA_KEY),
                version=s3_object["Metadata"].get(self.VERSION_KEY),
                alias=s3_object["Metadata"].get(self.ALIAS_KEY)
            )
        except ClientError as e:
            if e.response['Error']['Code'] == 'NoSuchKey':
                raise ModelNotFoundError(name)
            else:
                raise e

    def get_model(self, name: str) -> Model:
        try:
            path = f"{self.prefix}{name}.json"
            s3_object = self.client.get_object(Bucket=self.bucket, Key=path)
            return Model(
                json_schema=self._load_object_content(s3_object),
                s3_events_location=s3_object["Metadata"].get(self.METADATA_KEY),
                version=s3_object["Metadata"].get(self.VERSION_KEY),
                alias=s3_object["Metadata"].get(self.ALIAS_KEY)
            )
        except ClientError as e:
            if e.response['Error']['Code'] == 'NoSuchKey':
                raise ModelNotFoundError(name)
            else:
                raise e

    def get_models(self) -> List[Model]:
        objects = self.client.list_objects(
            Bucket=self.bucket, Prefix=self.prefix, Delimiter="/"
        ).get("Contents", [])

        s3_objects = (self.client.get_object(Bucket=self.bucket, Key=obj["Key"]) for obj in objects)
        result = []

        for s3_object in s3_objects:
            json_schema = self._load_object_content(s3_object)
            result.append(
                Model(
                    name=json_schema["title"],
                    json_schema=json_schema,
                    s3_events_location=s3_object["Metadata"].get(self.METADATA_KEY),
                    version=s3_object["Metadata"].get(self.VERSION_KEY)
                )
            )

        return result

    def get_models_cached(self) -> List[Model]:
        return self.get_models()

    @staticmethod
    def _load_object_content(s3_object):
        return json.loads(s3_object["Body"].read().decode("utf-8"))

    def save_model(self, model: Model):
        schema = serialize_store_model(model)
        body = json.dumps(schema, indent=4).encode("utf-8")
        self.client.put_object(
            Body=body,
            Bucket=self.bucket,
            Key=f"{self.prefix}{model.__name__}.json",
            Metadata={
                self.METADATA_KEY: model.s3_events_location,
                self.VERSION_KEY: model.version,
                self.ALIAS_KEY: "current"
            }
        )


class InMemoryModelStore(ModelStore):
    def __init__(self):
        self.models = {}

    def get_model(self, name: str) -> Model:
        if name not in self.models:
            raise ModelNotFoundError(name)
        return self.models[name]

    def delete_model(self, name: str) -> Model:
        if name not in self.models:
            raise ModelNotFoundError(name)
        return self.models.pop(name)

    def get_models(self) -> List[Model]:
        return self.models.values()

    def get_models_cached(self) -> List[Model]:
        return self.get_models()

    def save_model(self, model: Model):
        self.models[model.name] = model


class TelemetryModelDynamoDBModelStore(ModelStore):
    def __init__(self, table_name: str, region: str, page_size: int = 100):
        self.table_name = table_name
        config = Config(region_name=region, retries={"max_attempts": 20, "mode": "standard"})
        self.dynamodb_client = boto3.client("dynamodb", config=config)
        # TODO use dax client here
        self.dax_client = boto3.client("dynamodb", config=config)
        self.page_size = page_size

    def save_model(self, model: Model) -> None:
        """
        Optimistic locking could be used here if we do make a lot of updates
        :param model:
        :return:
        """
        try:
            # Cannot use transact get item because we need to know event_name AND version for that
            # (we do not know the version)
            current_model = self.get_model(model.name)
        except ModelNotFoundError:
            current_model = None

        if current_model is not None:
            # remove current alias from old model
            update_current_model = {
                "TableName": self.table_name,
                "Key": to_dynamodb_dict({
                    "event_name": model.name,
                    "version": current_model.version
                })["M"],
                "ReturnValuesOnConditionCheckFailure": "ALL"
            }
            update_current_model.update(update_items_params(alias="TODO set version or random string"))
            transact_items = [{"Update": update_current_model}]
        else:
            transact_items = []

        create_new_version = {
            "TableName": self.table_name,
            "Item": to_dynamodb_dict({
                "event_name": model.name,
                "version": model.version,
                "json_schema": model.json_schema,
                # version_creation_timestamp": datetime.utcnow().strftime(TIMESTAMP_FORMAT),
                "alias": "current",
                "version": model.version,
                "s3_events_location": model.s3_events_location
            })["M"],
        }
        transact_items.append({"Put": create_new_version})
        response = self.dynamodb_client.transact_write_items(TransactItems=transact_items)

        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            raise ModelStoreError(f"Could not save model '{model.name}' ({response})")

    def delete_model(self, name: str) -> Model:
        current_model = self.get_model(name)

        update_current_model = {
            "TableName": self.table_name,
            "Key": to_dynamodb_dict({
                "event_name": name,
                "version": current_model.version
            })["M"],
            "ReturnValuesOnConditionCheckFailure": "ALL"
        }

        update_current_model.update(update_items_params(alias="TODO set version or random string"))
        response = self.dynamodb_client.transact_write_items(TransactItems=[{"Update": update_current_model}])

        if not response["ResponseMetadata"]["HTTPStatusCode"] == 200:
            raise ModelStoreError(f"Could not delete model '{name}' ({response})")

        return current_model

    def get_model(self, name: str) -> Model:
        """
        Return the current version for the given model.
        Does not use GSI but instead queries the table directly, to be able to use consistent read
        :param name:
        :return:
        """
        response = self.dynamodb_client.query(
            TableName=self.table_name,
            ExpressionAttributeValues=to_dynamodb_dict({
                ':event_name': name,
                ':alias': 'current'
            })["M"],
            KeyConditionExpression='event_name = :event_name',
            # please note that filter expressions are executed after scan, so all data
            # for partition key "name" is still scanned
            # A FilterExpression is applied after the items have already been read;
            # the process of filtering does not consume any additional read capacity units.
            FilterExpression="alias = :alias",
            ConsistentRead=True
        )

        if len(response["Items"]) == 1:
            item = to_data_dict(response["Items"][0])
            return Model(
                name=name,
                version=item["version"],
                json_schema=item["json_schema"],
                s3_events_location=item["s3_events_location"]
            )
        elif len(response["Items"]) == 0:
            raise ModelNotFoundError(name)
        else:
            raise ModelStoreError(f"Found more than one current version for event_name {name}")

    def get_models(self) -> List[Model]:
        scan_parameters = {
            "TableName": self.table_name,
            "ExpressionAttributeValues": to_dynamodb_dict({':alias': 'current'})["M"],
            "Limit":  self.page_size,
            # please note that filter expressions are executed after scan, so all data
            # for partition key "name" is still scanned
            # A FilterExpression is applied after the items have already been read;
            # the process of filtering does not consume any additional read capacity units.
            "FilterExpression": "alias = :alias",
            "ConsistentRead": True
        }

        response = self.dynamodb_client.scan(**scan_parameters)
        items = response["Items"]

        while "LastEvaluatedKey" in response:
            response = self.dax_client.query(ExclusiveStartKey=response["LastEvaluatedKey"], **scan_parameters)
            items.extend(response["Items"])

        items = (to_data_dict(item) for item in items)
        return sorted(
            [(item["json_schema"], item["s3_events_location"]) for item in items],
            key=lambda t: t[0]["title"]
        )

    def get_models_cached(self) -> List[Model]:
        query_parameters = {
            "TableName": self.table_name,
            "IndexName": "model_current_versions",
            "ExpressionAttributeValues": to_dynamodb_dict({':alias': 'current'})["M"],
            "KeyConditionExpression": 'alias = :alias',
            "Limit": self.page_size,
            # Consistent reads are not supported on GSIs, and it's ok since we don't mind getting a stale version for event
            # endpoint (DAX TTL will be the main reason why we get stale data anyway)
            "ConsistentRead": False
        }

        response = self.dax_client.query(**query_parameters)
        items = response["Items"]

        while "LastEvaluatedKey" in response:
            response = self.dax_client.query(ExclusiveStartKey=response["LastEvaluatedKey"], **query_parameters)
            items.extend(response["Items"])

        items = (to_data_dict(item) for item in items)
        return sorted(
            [(item["json_schema"], item["s3_events_location"]) for item in items],
            key=lambda t: t[0]["title"]
        )


def to_dynamodb_dict(value: Union[str, int, dict, list, bool]) -> dict:
    if isinstance(value, str):
        return {"S": value}
    # test bool before int, since isinstance(False, int) == True
    elif isinstance(value, bool):
        return {"BOOL": value}
    elif isinstance(value, (int, float)):
        return {"N": value}
    elif isinstance(value, list):
        return {'L': [to_dynamodb_dict(item) for item in value]}
    elif isinstance(value, dict):
        return {'M': {k: to_dynamodb_dict(v) for k, v in value.items()}}
    else:
        raise ValueError(f"{type(value)} not supported")


def to_data_dict(value: dict) -> Union[str, int, dict, list, bool]:
    if isinstance(value, (str, bool, int, float)):
        return value
    elif isinstance(value, list):
        return [_unpack_dynamodb_dict(item) for item in value]
    elif isinstance(value, dict):
        return {name: _unpack_dynamodb_dict(value) for name, value in value.items()}
    else:
        raise ValueError(f"{type(value)} not supported")


def _unpack_dynamodb_dict(dynamodb_dict: dict) -> Union[str, int, dict, list, bool]:
    assert len(dynamodb_dict) == 1
    return to_data_dict(list(dynamodb_dict.values())[0])


def expression_attribute_names(item_attributes) -> dict:
    return {f"#{column_name}": column_name for column_name in item_attributes.keys()}


def expression_attribute_values(item_attributes) -> dict:
    return {f":{column_name}": to_dynamodb_dict(column_value)
            for column_name, column_value in item_attributes.items()}


def update_expression(item_attributes) -> str:
    parts = [f"#{column_name} = :{column_name}" for column_name in item_attributes.keys()]
    return f"SET {', '.join(parts)}"


def update_items_params(**attributes):
    return {
        "ExpressionAttributeNames": expression_attribute_names(attributes),
        "ExpressionAttributeValues": expression_attribute_values(attributes),
        "UpdateExpression": update_expression(attributes),
    }


def build_model_store(location):
    if location is None:
        return InMemoryModelStore()
    else:
        return TelemetryModelS3ModelStore(location)


MODEL_STORE_LOCATION = os.environ.get("MODEL_STORE_LOCATION")
store = build_model_store(MODEL_STORE_LOCATION)
