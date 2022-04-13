from pydantic import BaseModel, Field, validator
from typing import Dict, List, Any, Literal, Optional
from datetime import datetime, timezone
from uuid import uuid4
from copy import copy
from pydantic import create_model
import json
import hashlib


TIMESTAMP_FORMAT = '%Y-%m-%d %H:%M:%S'


class TelemetryModel(BaseModel):
    timestamp: datetime = Field(
        description='The UTC timestamp of the event (defaults to time this event was received)',
        default_factory=lambda: datetime.now(timezone.utc).strftime(TIMESTAMP_FORMAT)
    )

    event_id: str = Field(
        description='Unique identifier for the event (defaults to a uuid)',
        default_factory=uuid4
    )

    class Config:
        extra = 'forbid'
        allow_mutation = False


class MetaField(BaseModel):
    description: str = Field(
        default=None
    )
    type: Literal['boolean', 'float', 'number', 'integer', 'string', 'timestamp', 'array']
    default: Any
    pii: bool = False
    # if type is array, then items_type will be used
    items_type: Optional[Literal['boolean', 'float', 'number', 'integer', 'string', 'timestamp', 'array']]


class MetaModel(BaseModel):
    title: str
    type: str = "object"
    description: str = None
    properties: Dict[str, MetaField]
    required: List[str] = []
    additionalProperties: bool = False


# TODO once in python 3.10, use pattern matching
def to_type(type_name, items_type_name=None):
    if type_name == "string":
        return str
    elif type_name == "integer":
        return int
    elif type_name == "boolean":
        return bool
    elif type_name in ("float", "number"):
        return float
    elif type_name == "timestamp":
        return datetime
    elif type_name == "array":
        items_type = to_type(items_type_name)
        return list[items_type]
    else:
        raise NotImplementedError(f'No implementation for {type_name}')


def to_field_config(properties, required):
    type_ = to_type(properties["type"], properties.get('items_type'))

    if "default" in properties:
        default = properties["default"]
    elif not required:
        default = None
    else:
        default = ...

    new_properties = copy(properties)
    new_properties.pop("default", None)

    field = Field(default=default, **new_properties)
    return type_, field


def hash_string(string):
    return hashlib.sha1(string.encode('utf-8')).hexdigest()


def hash_string_validator(cls, string):
    return hash_string(string)


def create_model_dynamically(json_str):
    """
    Creates a Pydantic model using a json string. Useful for model deserialization, as well as dynamic model creation
    using http payloads
    :param json_str: example { "title": "TimBit", "type": "object", "properties": { "event_name": { "title": "Event Name", "default": "tim_bit", "type": "string" }, "size": { "title": "Size", "type": "float" }, "name": {"title": "Name", "description": "name of timbit", "pii": true, "type": "string"} }, "required": [ "name", "size" ], "additionalProperties": false }
    :return: a Pydantic model
    """
    schema = json.loads(json_str)

    # TODO handle nested models recursively
    field_config = {field_name: to_field_config(properties, field_name in schema["required"])
                    for field_name, properties in schema["properties"].items()}

    validators = {
        f'{field_name}_validator': validator(field_name, allow_reuse=True)(hash_string_validator)
        for field_name, properties in schema["properties"].items() if properties.get('pii', False)
    }

    # TODO find a way to pass "required" property
    return create_model(schema['title'], __base__=TelemetryModel, __validators__=validators, **field_config)
