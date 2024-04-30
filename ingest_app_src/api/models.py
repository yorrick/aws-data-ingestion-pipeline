from functools import partial
from ipaddress import IPv4Address

from cryptography.fernet import Fernet
from pydantic import (
    BaseModel,
    Field,
    validator,
    StrictInt,
    StrictBool,
    StrictStr,
    Extra,
)
from pydantic.fields import FieldInfo
from typing import Dict, Any, Literal, Optional, Type, Callable, Tuple, List, Union
from datetime import datetime
import pytz
from uuid import uuid4
from copy import deepcopy, copy
from pydantic import create_model
import re
import hashlib

from api.kms import KMSDataKey

TIMESTAMP_FORMAT = "%Y-%m-%d %H:%M:%S.%f"
# kept for backwards compatibility on infrapackman-dev sync_end table, remove this once fix is deployed in packman
ALTERNATE_TIMESTAMP_FORMAT = "%Y-%m-%dT%H:%M:%S%z"
FIELD_NAME_RE = r"^[a-z][a-z;A-Z;\d_]+$"
RESERVED_FIELD_NAMES = (
    "timestamp",
    "event_name",
    "event_id",
    "ingest_timestamp",
    "version",
    "extra_fields",
)
PYDANTIC_DATE_TIME_TYPE = "date-time"
HTTP_HEADER_CLIENT_IP_TYPE = "#http_header_client_ip"
HTTP_HEADER_CLIENT_COUNTRY_TYPE = "#http_header_client_country"


class BaseTelemetryModel(BaseModel):
    timestamp: datetime = Field(
        description="The UTC timestamp of the event (defaults to time this event was received)"
    )

    event_id: str = Field(
        description="Unique identifier for the event (defaults to a uuid)",
        default_factory=uuid4,
    )

    event_name: str = Field(..., description="type of event, used as discriminator")

    @validator("timestamp", pre=True)
    def parse_timestamp(cls, value):
        return _timestamp_validator_function(value)

    class Config:
        allow_mutation = False


class TelemetryModel(BaseTelemetryModel):
    class Config:
        extra = Extra.forbid


class AllowExtraFieldsTelemetryModel(BaseTelemetryModel):
    class Config:
        extra = Extra.allow


SIMPLE_TYPES = ("boolean", "float", "integer", "string", "timestamp")
ALLOWED_TYPES_FOR_DATA_PROTECTION = (
    "string",
    "array<string>",
    HTTP_HEADER_CLIENT_IP_TYPE,
    HTTP_HEADER_CLIENT_COUNTRY_TYPE,
)


class MetaField(BaseModel, extra=Extra.forbid):
    description: str = Field(default=None)
    type: Literal[
        SIMPLE_TYPES
        + (HTTP_HEADER_CLIENT_IP_TYPE,)
        + (HTTP_HEADER_CLIENT_COUNTRY_TYPE,)
        + tuple(f"array<{simple_type}>" for simple_type in SIMPLE_TYPES)
    ]
    default: Any
    pii: bool = False
    data_protection: Literal["hashing", "hashing_with_salt", "encryption", None] = None


class MetaModel(BaseModel, extra=Extra.forbid):
    event_name: str
    description: Optional[str] = None
    fields: Dict[str, MetaField]

    @validator("event_name")
    def event_name_validator(cls, value):
        if not re.search(FIELD_NAME_RE, value):
            raise ValueError(
                f"event_name '{value}' does not match allowed pattern {FIELD_NAME_RE}"
            )
        return value

    @validator("fields")
    def fields_validator(cls, value):
        for field_name, field in value.items():
            if field_name in RESERVED_FIELD_NAMES:
                raise ValueError(f"field name '{field_name}' is reserved")

            if not re.search(FIELD_NAME_RE, field_name):
                raise ValueError(
                    f"field_name '{field_name} does not match allowed pattern {FIELD_NAME_RE}"
                )

            if field.type == HTTP_HEADER_CLIENT_IP_TYPE and field.default is not None:
                raise ValueError(
                    f"field '{field_name}' type is '{HTTP_HEADER_CLIENT_IP_TYPE}' so default value must be null"
                    f" (field cannot be required)"
                )

            # should we allow a default country?
            if (
                field.type == HTTP_HEADER_CLIENT_COUNTRY_TYPE
                and field.default is not None
            ):
                raise ValueError(
                    f"field '{field_name}' type is '{HTTP_HEADER_CLIENT_IP_TYPE}' so default value must be null"
                    f" (field cannot be required)"
                )

            if (
                field.data_protection is not None
                and field.type not in ALLOWED_TYPES_FOR_DATA_PROTECTION
            ):
                raise ValueError(
                    f"field '{field_name}' data_protection is '{field.data_protection}' so type must be one of {ALLOWED_TYPES_FOR_DATA_PROTECTION}"
                )

        return value


def serialize_api_model(
    model: Type[BaseTelemetryModel], delete_parent_properties: bool = True
) -> dict:
    """
    Transforms a pydantic model into a dict to be returned by the API
    :param model: pydantic model
    :param delete_parent_properties: whether to delete parent properties, it is useful to keep them when
    serialized model is used to create Glue table
    :return: a dict representation of that model
    """
    schema = deepcopy(model.schema())

    if delete_parent_properties:
        parent_properties = set(TelemetryModel.schema()["properties"].keys())
        for parent_property in parent_properties:
            del schema["properties"][parent_property]

    # materialize default null values for optional fields
    for field_name, props in schema["properties"].items():
        if field_name not in schema.get("required", []) and "default" not in props:
            props["default"] = None

        if props["type"] == "number":
            props["type"] = "float"

        if is_timestamp_field(props):
            props["type"] = "timestamp"
            del props["format"]

        if is_client_ip_field(props):
            props["type"] = HTTP_HEADER_CLIENT_IP_TYPE
            del props["format"]
            del props["extra"]

        if is_client_country_field(props):
            props["type"] = HTTP_HEADER_CLIENT_COUNTRY_TYPE
            del props["extra"]

        if is_array_timestamp_field(props):
            props["type"] = f"array<timestamp>"
            del props["items"]
        elif props["type"] == "array":
            props["type"] = f"array<{props['items']['type']}>"
            del props["items"]

    for property_values in schema["properties"].values():
        del property_values["title"]

    del schema["type"]

    if "additionalProperties" in schema:
        del schema["additionalProperties"]
    schema.pop("required", None)

    schema["event_name"] = schema.pop("title")

    schema["fields"] = schema["properties"]
    del schema["properties"]

    return schema


def deserialize_api_model(
    schema: dict,
    data_key: KMSDataKey,
    field_hash_salts: Dict[str, str],
    model_validation_allow_extra_fields: bool,
) -> Type[BaseTelemetryModel]:
    """
    Creates a Pydantic model using a json string payload that we receive from the API
    :param schema
    :param data_key: KMSDataKey, only necessary for models that are used to parse events
    :param field_hash_salts: dict of field name to hash salt, only necessary for models that are used to parse events
    :param model_validation_allow_extra_fields: whether to allow extra fields in the model, only used for models that are used to parse events
    :return: a Pydantic model
    """
    event_name = schema["event_name"]
    schema["fields"]["event_name"] = {
        "type": "string",
        "default": event_name,
        "description": "Event discriminator",
    }

    # handle array types
    for field_name, props in schema["fields"].items():
        if match := re.search(ARRAY_TYPE_RE, props["type"]):
            items_type = match.group(1)
            props["type"] = "array"
            props["items"] = {"type": items_type}

    schema["required"] = [
        field_name
        for field_name, props in schema["fields"].items()
        if "default" not in props
    ]

    schema["properties"] = schema["fields"]
    del schema["fields"]

    return _deserialize_model(
        schema,
        event_name,
        data_key,
        field_hash_salts,
        model_validation_allow_extra_fields,
    )


def serialize_store_model(
    model: BaseTelemetryModel, remove_timestamp_field: bool = True
) -> dict:
    """
    Transforms a pydantic model into a dict to be stored in the model store
    :param model: pydantic model
    :param remove_timestamp_field: whether to remove the timestamp field, it is useful to keep it
    when generating test events
    :return: a dict representation of that model
    """
    properties_to_remove = set(BaseTelemetryModel.schema()["properties"].keys())
    properties_to_remove.discard("event_name")

    if not remove_timestamp_field:
        properties_to_remove.discard("timestamp")

    # deepcopy is necessary since modifying schema will modify underlying model otherwise.
    schema = deepcopy(model.schema())
    required_fields = set(schema.get("required", []))
    schema["required"] = sorted(list(required_fields - properties_to_remove))

    # those need to be removed so they don't hide TelemetryModel field when Model is deserialized
    for parent_property in properties_to_remove:
        del schema["properties"][parent_property]

    return schema


def deserialize_store_model(
    schema: dict,
    data_key: KMSDataKey,
    field_hash_salts: Dict[str, str],
    model_validation_allow_extra_fields: bool,
) -> Type[BaseTelemetryModel]:
    """
    Creates a Pydantic model using a json string from model store
    :param schema
    :param data_key: KMSDataKey, only necessary for models that are used to parse events
    (and encrypt fields, since encryption happens at parse time)
    :param field_hash_salts: dict of field name to hash salt, only necessary for models that are used to parse events
    :param model_validation_allow_extra_fields: whether to allow extra fields in the model, only used for models that are used to parse events
    :return: a Pydantic model
    """
    return _deserialize_model(
        schema,
        schema["title"],
        data_key,
        field_hash_salts,
        model_validation_allow_extra_fields,
    )


def _deserialize_model(
    schema: dict,
    event_name: str,
    data_key: KMSDataKey,
    field_hash_salts: Dict[str, str],
    model_validation_allow_extra_fields: bool,
) -> Type[BaseTelemetryModel]:
    field_config = {
        field_name: to_field_config(
            properties, field_name in schema.get("required", [])
        )
        for field_name, properties in schema["properties"].items()
    }

    validators = {
        f"{field_name}_validator": pydantic_validator
        for field_name, properties in schema["properties"].items()
        if (
            pydantic_validator := _get_validator(
                field_name, properties, data_key, field_hash_salts
            )
        )
        is not None
    }

    base_model = (
        AllowExtraFieldsTelemetryModel
        if model_validation_allow_extra_fields
        else TelemetryModel
    )

    return create_model(
        event_name, __base__=base_model, __validators__=validators, **field_config
    )


def _get_validator(
    field_name: str,
    properties: dict,
    data_key: KMSDataKey,
    field_hash_salts: Dict[str, str],
) -> Optional[Callable]:
    data_protection = properties.get("data_protection")

    if data_protection is not None:
        if data_protection == "hashing":
            return validator(field_name, allow_reuse=True)(hash_string_validator)
        if data_protection == "hashing_with_salt":
            return validator(field_name, allow_reuse=True)(
                partial(
                    hash_string_with_salt_validator,
                    field_name=field_name,
                    string_salt=field_hash_salts.get(field_name),
                )
            )
        if data_protection == "encryption":
            return validator(field_name, allow_reuse=True)(
                partial(encrypt_string_validator, data_key=data_key)
            )

    if is_timestamp_field(properties):
        return validator(field_name, allow_reuse=True)(timestamp_validator)

    if is_client_ip_field(properties):
        return validator(field_name, allow_reuse=True)(ip_address_validator)

    if is_array_timestamp_field(properties):
        return validator(field_name, allow_reuse=True)(array_timestamp_validator)

    return None


ARRAY_TYPE_RE = re.compile(r"array<(.+)>")


# TODO once in python 3.10, use pattern matching
def to_type(type_name: str, items_type_name=None):
    if type_name == "string":
        return StrictStr
    elif type_name == HTTP_HEADER_CLIENT_IP_TYPE:
        return IPv4Address
    elif type_name == HTTP_HEADER_CLIENT_COUNTRY_TYPE:
        return StrictStr
    elif type_name == "integer":
        return StrictInt
    elif type_name == "boolean":
        return StrictBool
    elif type_name in ("number", "float"):
        # we don't use StrictFloat since it fails when clients send "2" instead of "2.0" and we find this to restrictive
        return float
    elif type_name == "timestamp":
        return datetime
    elif type_name == "array":
        items_type = to_type(items_type_name)
        return list[items_type]
    else:
        raise NotImplementedError(f"No implementation for {type_name}")


def to_field_config(properties, required: bool) -> Tuple[Type, FieldInfo]:
    type_ = to_type(properties["type"], properties.get("items", {}).get("type"))

    if "default" in properties:
        default = properties["default"]
    elif not required:
        default = None
    else:
        default = ...

    new_properties = copy(properties)

    if properties["type"] == HTTP_HEADER_CLIENT_IP_TYPE:
        new_properties["extra"] = {"dynamic_default_value": HTTP_HEADER_CLIENT_IP_TYPE}

    if properties["type"] == HTTP_HEADER_CLIENT_COUNTRY_TYPE:
        new_properties["extra"] = {
            "dynamic_default_value": HTTP_HEADER_CLIENT_COUNTRY_TYPE
        }

    new_properties.pop("default", None)

    field = FieldInfo(default=default, **new_properties)
    return type_, field


def hash_string(string: str):
    # Use a robust hashing technique https://codesigningstore.com/hash-algorithm-comparison
    return hashlib.sha512(string.encode("utf-8")).hexdigest()


def hash_string_validator(cls, string: Union[str, List[str]]):
    if isinstance(string, list):
        return [hash_string(s) for s in string]
    else:
        return hash_string(string)


def hash_string_with_salt_validator(
    cls, string: Union[str, List[str]], field_name, string_salt
):
    if string_salt is None:
        raise ValueError(f"Missing salt for field '{field_name}'")

    if isinstance(string, list):
        return [hash_string(s + string_salt) for s in string]
    else:
        return hash_string(string + string_salt)


def encrypt_string_validator(cls, string, data_key: KMSDataKey):
    if string is None:
        return None

    if not isinstance(string, str):
        string = str(string)

    f = Fernet(data_key.plaintext)
    encrypted_data = f.encrypt(string.encode("utf-8"))
    return f"{data_key.encrypted.decode('utf-8')}:{encrypted_data.decode('utf-8')}"


def timestamp_validator(cls, string):
    return _timestamp_validator_function(string)


def array_timestamp_validator(cls, string_list):
    return [_timestamp_validator_function(string) for string in string_list]


def _timestamp_validator_function(string):
    if string is None:
        return None

    try:
        return datetime.strptime(string, TIMESTAMP_FORMAT)
    except ValueError as e:
        try:
            return datetime.strptime(string, ALTERNATE_TIMESTAMP_FORMAT).astimezone(
                pytz.utc
            )
        except ValueError as e2:
            raise e


def ip_address_validator(cls, string):
    return IPv4Address(string)


class ModelDifference(object):
    def __init__(
        self, old_model: Type[BaseTelemetryModel], new_model: Type[BaseTelemetryModel]
    ):
        old_schema = serialize_api_model(old_model)["fields"]
        new_schema = serialize_api_model(new_model)["fields"]

        old_model_prop_names = set(old_schema.keys())
        new_model_prop_names = set(new_schema.keys())

        old_props = lambda keys: {key: old_schema[key] for key in keys}
        new_props = lambda keys: {key: new_schema[key] for key in keys}

        self.removed_fields = old_props(
            old_model_prop_names.difference(new_model_prop_names)
        )

        common_fields = old_model_prop_names.intersection(new_model_prop_names)
        old_common_fields = old_props(common_fields)
        new_common_fields = new_props(common_fields)
        self.updated_fields = {
            prop_name: {"old": old_prop, "new": new_common_fields[prop_name]}
            for prop_name, old_prop in old_common_fields.items()
            if not old_prop == new_common_fields[prop_name]
        }

        self.added_fields = {
            prop_name: new_schema[prop_name]
            for prop_name in new_model_prop_names.difference(old_model_prop_names)
        }

    @property
    def _removed_fields_backward_compatible(self):
        return not len(self.removed_fields) > 0

    @property
    def _updated_fields_backward_compatible(self):
        return all(
            (props["old"]["type"] == props["new"]["type"])
            and (
                props["old"].get("data_protection")
                == props["new"].get("data_protection")
            )
            and not ("default" in props["old"] and "default" not in props["new"])
            for props in self.updated_fields.values()
        )

    @property
    def _added_fields_backward_compatible(self):
        return all("default" in prop for prop in self.added_fields.values())

    @property
    def is_backward_compatible(self) -> bool:
        return (
            self._removed_fields_backward_compatible
            and self._updated_fields_backward_compatible
            and self._added_fields_backward_compatible
        )

    def __repr__(self):
        return f"ModelDifference(removed_fields={self.removed_fields}, updated_fields={self.updated_fields}, added_fields={self.added_fields})"


class ModelNotBackwardCompatibleError(Exception):
    def __init__(self, diff):
        self.diff = diff


def is_timestamp_field(field_properties: Dict) -> bool:
    return (
        field_properties["type"] == "string"
        and field_properties.get("format") == PYDANTIC_DATE_TIME_TYPE
    )


def is_client_ip_field(field_properties: Dict) -> bool:
    return (
        field_properties.get("extra", {}).get("dynamic_default_value")
        == HTTP_HEADER_CLIENT_IP_TYPE
    )


def is_client_country_field(field_properties: Dict) -> bool:
    return (
        field_properties.get("extra", {}).get("dynamic_default_value")
        == HTTP_HEADER_CLIENT_COUNTRY_TYPE
    )


def is_array_timestamp_field(field_properties: Dict) -> bool:
    return (
        field_properties["type"] == "array"
        and field_properties["items"]["type"] == "string"
        and field_properties["items"].get("format") == PYDANTIC_DATE_TIME_TYPE
    )
