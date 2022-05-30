import json

from boto3.dynamodb.conditions import Attr
from botocore.config import Config
from botocore.exceptions import ClientError

from api.models import serialize_store_model, TelemetryModel
from typing import Dict, List, Tuple, Union
from urllib.parse import urlparse
import boto3
import os


# TODO
#  - create a dataclass for models, so return types of store methods can be that dataclass instead of tuples
#  - create a new "get_models_cached" method on model store that can be used by event endpoint
#  - get_models non cached method will need to scan the whole table (cannot use GSI because we need consistent reads) but maybe we can just return the model names


class ModelNotFoundError(Exception):
    def __init__(self, model_name):
        self.model_name = model_name

    def __str__(self):
        return repr(self.model_name)


class ModelStoreError(Exception):
    def __init__(self, message):
        self.message = message

    def __str__(self):
        return repr(self.message)


class ModelStore:
    def save_model(self, model: TelemetryModel, s3_path: str) -> None:
        raise NotImplementedError()

    def delete_model(self, name: str) -> Tuple[Dict, str]:
        raise NotImplementedError()

    def get_model(self, name: str) -> Tuple[Dict, str]:
        raise NotImplementedError()

    def get_models(self) -> List[Tuple[Dict, str]]:
        raise NotImplementedError()

    def get_models_cached(self) -> List[Tuple[Dict, str]]:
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

    def get_models_cached(self) -> List[Tuple[Dict, str]]:
        return self.get_models()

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

    def get_models_cached(self) -> List[Tuple[Dict, str]]:
        return self.get_models()

    def save_model(self, model: TelemetryModel, s3_path: str):
        self.models[model.__name__] = (serialize_store_model(model), s3_path)


class TelemetryModelDynamoDBModelStore(ModelStore):
    def __init__(self, table_name: str, region: str, page_size: int =100):
        self.table_name = table_name
        config = Config(region_name=region, retries={"max_attempts": 20, "mode": "standard"})
        self.dynamodb_client = boto3.client("dynamodb", config=config)
        # TODO use dax client here
        self.dax_client = boto3.client("dynamodb", config=config)
        self.page_size = page_size

    def save_model(self, model: TelemetryModel, s3_path: str) -> None:
        # TODO open a transaction, create a new item with current alias, then update previous item with current alias
        # Use transactgetitems to fetch item with current alias
        # then transactwriteitem for update and create, with optimistic locking
        raise NotImplementedError()

    def delete_model(self, name: str) -> Tuple[Dict, str]:
        raise NotImplementedError()

    def get_model(self, name: str) -> Tuple[Dict, str]:
        """
        Return the current version for the given model.
        Does not use GSI but instead queries the table directly, to be able to use consistent read
        :param name:
        :return:
        """
        response = self.dynamodb_client.query(
            TableName=self.table_name,
            ExpressionAttributeValues={
                ':event_name': {'S': name},
                ':alias': {'S': 'current'}
            },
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
            return item["json_schema"], item["s3_events_location"]
        elif len(response["Items"]) == 0:
            raise ModelNotFoundError(name)
        else:
            raise ModelStoreError(f"Found more than one current version for event_name {name}")

    def get_models(self) -> List[Tuple[Dict, str]]:
        scan_parameters = {
            "TableName": self.table_name,
            "ExpressionAttributeValues": {
                ':alias': {'S': 'current'}
            },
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

    def get_models_cached(self) -> List[Tuple[Dict, str]]:
        query_parameters = {
            "TableName": self.table_name,
            "IndexName": "model_current_versions",
            "ExpressionAttributeValues": {':alias': {'S': 'current'}},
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


def update_items_params(attributes):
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
