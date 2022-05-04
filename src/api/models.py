from pydantic import BaseModel, Field, validator, StrictInt, StrictBool, StrictStr, StrictFloat
from pydantic.fields import FieldInfo
from typing import Dict, List, Any, Literal, Optional, Type
from datetime import datetime, timezone
from uuid import uuid4
from copy import deepcopy, copy
from pydantic import create_model
import re
import hashlib


TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S"


class TelemetryModel(BaseModel):
    timestamp: datetime = Field(
        description="The UTC timestamp of the event (defaults to time this event was received)",
        default_factory=lambda: datetime.now(timezone.utc).strftime(TIMESTAMP_FORMAT),
    )

    event_id: str = Field(
        description="Unique identifier for the event (defaults to a uuid)",
        default_factory=uuid4,
    )

    event_name: str = Field(..., description="type of event, used as discriminator")

    class Config:
        extra = "forbid"
        allow_mutation = False


SIMPLE_TYPES = ("boolean", "number", "float", "integer", "string", "timestamp")


class MetaField(BaseModel):
    description: str = Field(default=None)
    type: Literal[
        SIMPLE_TYPES + tuple(f"array<{simple_type}>" for simple_type in SIMPLE_TYPES)
    ]
    default: Any
    pii: bool = False


class MetaModel(BaseModel):
    event_name: str
    description: Optional[str] = None
    properties: Dict[str, MetaField]
    required: List[str] = []


def serialize_api_model(model: TelemetryModel) -> dict:
    """
    Transforms a pydantic model into a dict
    :param model: pydantic model
    :return: a dict representation of that model
    """
    parent_properties = set(TelemetryModel.schema()["properties"].keys())
    schema = deepcopy(model.schema())

    for parent_property in parent_properties:
        del schema["properties"][parent_property]

    # materialize default null values for optional fields
    for field_name, props in schema["properties"].items():
        if field_name not in schema["required"] and "default" not in props:
            props["default"] = None

    for property_values in schema["properties"].values():
        del property_values["title"]

    del schema["type"]
    del schema["additionalProperties"]

    schema["event_name"] = schema.pop("title")

    return schema


def deserialize_api_model(schema: dict) -> Type[TelemetryModel]:
    """
    Creates a Pydantic model using a json string payload
    :param schema
    :return: a Pydantic model
    """
    event_name = schema["event_name"]
    schema["properties"]["event_name"] = {"type": "string", "default": event_name}

    # handle array types
    for field_name, props in schema["properties"].items():
        if match := re.search(ARRAY_TYPE_RE, props["type"]):
            items_type = match.group(1)
            props["type"] = "array"
            props["items"] = {"type": items_type}

    return _deserialize_model(schema, event_name)


def serialize_store_model(model: TelemetryModel) -> dict:
    """
    Transforms a pydantic model into a dict
    :param model: pydantic model
    :return: a dict representation of that model
    """
    parent_properties = set(TelemetryModel.schema()["properties"].keys())
    parent_properties.discard("event_name")
    # deepcopy is necessary since modifying schema will modify underlying model otherwise.
    schema = deepcopy(model.schema())

    # those need to be removed so they don't hide TelemetryModel field when Model is deserialized
    for parent_property in parent_properties:
        del schema["properties"][parent_property]

    return schema


def deserialize_store_model(schema: dict) -> Type[TelemetryModel]:
    """
    Creates a Pydantic model using a json string from model store
    :param schema
    :return: a Pydantic model
    """
    return _deserialize_model(schema, schema["title"])


def _deserialize_model(schema: dict, event_name: str) -> Type[TelemetryModel]:
    field_config = {
        field_name: to_field_config(properties, field_name in schema["required"])
        for field_name, properties in schema["properties"].items()
    }

    validators = {
        f"{field_name}_validator": validator(field_name, allow_reuse=True)(
            hash_string_validator
        )
        for field_name, properties in schema["properties"].items()
        if properties.get("pii", False)
    }

    return create_model(
        event_name, __base__=TelemetryModel, __validators__=validators, **field_config
    )


ARRAY_TYPE_RE = re.compile(r"array<(.+)>")


# TODO once in python 3.10, use pattern matching
def to_type(type_name, items_type_name=None):
    if type_name == "string":
        return StrictStr
    elif type_name == "integer":
        return StrictInt
    elif type_name == "boolean":
        return StrictBool
    elif type_name in ("number", "float"):
        return StrictFloat
    elif type_name == "timestamp":
        return datetime
    elif type_name == "array":
        items_type = to_type(items_type_name)
        return list[items_type]
    else:
        raise NotImplementedError(f"No implementation for {type_name}")


def to_field_config(properties, required):
    type_ = to_type(properties["type"], properties.get("items", {}).get("type"))

    if "default" in properties:
        default = properties["default"]
    elif not required:
        default = None
    else:
        default = ...

    new_properties = copy(properties)
    new_properties.pop("default", None)

    field = FieldInfo(default=default, **new_properties)
    return type_, field


def hash_string(string):
    return hashlib.sha1(string.encode("utf-8")).hexdigest()


def hash_string_validator(cls, string):
    return hash_string(string)
