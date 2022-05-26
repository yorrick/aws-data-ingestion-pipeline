import json
from typing import Union

import boto3
from botocore.config import Config


TABLE_NAME = "model_version"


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


def truncate_table(table_name):
    dynamo = boto3.resource('dynamodb', config=Config(region_name='us-east-1'))
    table = dynamo.Table(table_name)

    # get the table keys
    tableKeyNames = [key.get("AttributeName") for key in table.key_schema]

    # Only retrieve the keys for each item in the table (minimize data transfer)
    projectionExpression = ", ".join('#' + key for key in tableKeyNames)
    expressionAttrNames = {'#' + key: key for key in tableKeyNames}

    page = table.scan(ProjectionExpression=projectionExpression, ExpressionAttributeNames=expressionAttrNames)
    with table.batch_writer() as batch:
        while page["Count"] > 0:
            # Delete items in batches
            for itemKeys in page["Items"]:
                batch.delete_item(Key=itemKeys)
            # Fetch the next page
            if 'LastEvaluatedKey' in page:
                page = table.scan(
                    ProjectionExpression=projectionExpression, ExpressionAttributeNames=expressionAttrNames,
                    ExclusiveStartKey=page['LastEvaluatedKey'])
            else:
                break


def setup_function():
    truncate_table(TABLE_NAME)


# def teardown_function():
#     truncate_table(TABLE_NAME)


def test_dynamodb_data_conversion():
    assert to_dynamodb_dict({
        "event_name": "ping",
        "version": "v2022-05-13_15-09-40"
    })["M"] == {
        'event_name': {'S': 'ping'},
        'version': {'S': 'v2022-05-13_15-09-40'}
    }

    assert to_dynamodb_dict({
        "source": {
            "type": "string",
            "description": "Source of Ping event"
        }
    }) == {
        'M': {
            'source': {
                'M': {
                    'type': {'S': 'string'},
                    'description': {'S': 'Source of Ping event'}
                }
            }
        }
    }

    assert to_data_dict({
        'source': {
            'M': {
                'type': {'S': 'string'},
                'description': {'S': 'Source of Ping event'}
            }
        }
    }) == {
        "source": {
            "type": "string",
            "description": "Source of Ping event"
        }
    }

def test_dynamodb_utils():
    assert expression_attribute_names({
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "version_alias": "latest",
    }) == {
        '#version_creation_timestamp': 'version_creation_timestamp',
        '#version_alias': 'version_alias',
    }

    assert expression_attribute_values({
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "version_alias": "latest",

        "json_schema": {
            "title": "ping",
            "type": "object",
            "additionalProperties": False
        }
    }) == {
        ':version_creation_timestamp': {'S': '2022-05-13 15:09:40.125488'},
        ':version_alias': {'S': 'latest'},
        ':json_schema': {
            'M': {
                'title': {'S': 'ping'},
                'type': {'S': 'object'},
                'additionalProperties': {'BOOL': False}
            }
        }
    }

    assert update_expression({
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "version_alias": "latest",

        "json_schema": {
            "title": "ping",
            "type": "object",
        }
    }) == "SET #version_creation_timestamp = :version_creation_timestamp, " \
          "#version_alias = :version_alias, #json_schema = :json_schema"


def update_items_params(attributes):
    return {
        "ExpressionAttributeNames": expression_attribute_names(attributes),
        "ExpressionAttributeValues": expression_attribute_values(attributes),
        "UpdateExpression": update_expression(attributes),
    }


def test_real_put_item():
    client = boto3.client("dynamodb", config=Config(region_name='us-east-1'))

    item_attributes = {
        "version_creation_timestamp": "2022-05-13 15:09:40.125488",
        "version_alias": "current",

        "json_schema": {
            "title": "ping",
            "type": "object",
            "properties": {
                "event_name": {
                    "title": "Event Name",
                    "description": "Event discriminator",
                    "default": "ping",
                    "type": "string"
                },
                "source": {
                    "title": "Source",
                    "description": "Source of ping, like monitoring, or Github CI/CD",
                    "type": "string"
                }
            },
            "required": [
                "source"
            ],
            "additionalProperties": False
        }
    }

    key = to_dynamodb_dict({
        "event_name": "ping",
        "version": "v2022-05-13_15-09-40"
    })["M"]

    response = client.update_item(
        Key=key,
        TableName=TABLE_NAME,
        ReturnValues="ALL_NEW",
        **update_items_params(item_attributes)
        # TODO handle concurent writes with ConditionExpression and atomic counters (optimistic locking)
    )

    print(json.dumps(response, indent=4))
    assert response["ResponseMetadata"]["HTTPStatusCode"] == 200

    response = client.get_item(
        TableName=TABLE_NAME,
        Key=key
    )

    print('----------------------------------------------------------------')
    print(json.dumps(response, indent=4))
    assert response["ResponseMetadata"]["HTTPStatusCode"] == 200


def test_get_current_versions():
    client = boto3.client("dynamodb", config=Config(region_name='us-east-1'))

    assert client.update_item(
        Key=to_dynamodb_dict({
            "event_name": "ping",
            "version": "v2022-05-13_15-09-40"
        })["M"],
        TableName=TABLE_NAME,
        ReturnValues="ALL_NEW",
        **update_items_params({
            "version_creation_timestamp": "2022-05-13 15:09:40.125488",
            "alias": "v2022-05-13_15-09-40",

            "json_schema": {
                "title": "ping",
                "type": "object",
                "properties": {
                    "event_name": {
                        "title": "Event Name",
                        "description": "Event discriminator",
                        "default": "ping",
                        "type": "string"
                    },
                    "source": {
                        "title": "Source",
                        "description": "Source of ping, like monitoring, or Github CI/CD",
                        "type": "string"
                    }
                },
                "required": [
                    "source"
                ],
                "additionalProperties": False
            }
        })
    )["ResponseMetadata"]["HTTPStatusCode"] == 200

    assert client.update_item(
        Key=to_dynamodb_dict({
            "event_name": "ping",
            "version": "v2022-05-14_10-01-50"
        })["M"],
        TableName=TABLE_NAME,
        ReturnValues="ALL_NEW",
        **update_items_params({
            "version_creation_timestamp": "2022-05-14 10:10:50.913459",
            "alias": "current",

            "json_schema": {
                "title": "ping",
                "type": "object",
                "properties": {
                    "event_name": {
                        "title": "Event Name",
                        "description": "Event discriminator",
                        "default": "ping",
                        "type": "string"
                    },
                    "source": {
                        "title": "Source",
                        "description": "Source of ping, like monitoring, or Github CI/CD",
                        "type": "string",
                        "default": "Unknown"
                    }
                },
                "required": [],
                "additionalProperties": False
            }
        })
    )["ResponseMetadata"]["HTTPStatusCode"] == 200

    assert client.update_item(
        Key=to_dynamodb_dict({
            "event_name": "person",
            "version": "v2022-05-14_10-01-50"
        })["M"],
        TableName=TABLE_NAME,
        ReturnValues="ALL_NEW",
        **update_items_params({
            "version_creation_timestamp": "2022-05-14 10:10:50.913459",
            "alias": "current",

            "json_schema": {
                "title": "person",
                "type": "object",
                "properties": {
                    "event_name": {
                        "title": "Event Name",
                        "description": "Event discriminator",
                        "default": "ping",
                        "type": "string"
                    },
                    "age": {
                        "title": "Ahe",
                        "description": "Age of the person",
                        "type": "integer"
                    }
                },
                "required": [
                    "age"
                ],
                "additionalProperties": False
            }
        })
    )["ResponseMetadata"]["HTTPStatusCode"] == 200

    current_versions = get_all_current_model_versions(client)
    assert len(current_versions) == 2
    assert sorted([v["version"] for v in current_versions]) == ["v2022-05-14_10-01-50", "v2022-05-14_10-01-50"]

    current_version = get_current_model_version(client, "ping")
    assert current_version["version"] == "v2022-05-14_10-01-50"


def get_all_current_model_versions(client):
    response = client.query(
        TableName=TABLE_NAME,
        IndexName="model_current_versions",
        ExpressionAttributeValues={
            ':alias': {
                'S': 'current',
            },
        },
        KeyConditionExpression='alias = :alias',
    )

    # TODO handle errors
    assert 'LastEvaluatedKey' not in response
    return [to_data_dict(item) for item in response["Items"]]


def get_current_model_version(client, event_name):
    response = client.query(
        TableName=TABLE_NAME,
        IndexName="model_current_versions",
        ExpressionAttributeValues={
            ':alias': {'S': 'current'},
            ':event_name': {'S': event_name},
        },
        KeyConditionExpression='alias = :alias AND event_name = :event_name',
    )

    # TODO handle errors
    print(response)
    assert len(response["Items"]) == 1
    return to_data_dict(response["Items"][0])
