from api.glue import SIMPLE_TYPES_MAPPING
from api.kms import KMSDataKey
from api.models import (
    TelemetryModel,
    deserialize_api_model,
    deserialize_store_model,
    MetaModel,
    MetaField,
    serialize_store_model,
    serialize_api_model,
    ModelDifference,
    SIMPLE_TYPES,
    HTTP_HEADER_CLIENT_IP_TYPE,
)
from pydantic import Field
from typing_extensions import Literal
from typing import Optional
import json
from pydantic import ValidationError
import pytest


def test_dynamic_schema_creation():
    class Animal(TelemetryModel):
        event_name: Literal["animal"] = "animal"
        name: str = Field(
            default=...,  # Field is required
            description="Person's name",
            min_length=1,  # No empty strings
            pii=True,
            data_protection="hashing",
        )
        teeth: Optional[int] = None

    # serialize Animal model definition
    animal_json_schema = Animal.schema()
    dynamic_model_schema = deserialize_store_model(
        animal_json_schema,
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    ).schema()

    assert type(dynamic_model_schema) == dict
    assert animal_json_schema == dynamic_model_schema


def test_data_protection(current_timestamp):
    schema = {
        "event_name": "person",
        "fields": {
            "event_name": {
                "title": "Event Name",
                "default": "person",
                "enum": ["person"],
                "type": "string",
            },
            "age": {"title": "Age", "type": "integer", "default": None},
            "hashed_name": {
                "title": "Name",
                "description": "Person's name",
                "minLength": 1,
                "pii": True,
                "data_protection": "hashing",
                "type": "string",
            },
            "hashed_name_with_salt": {
                "title": "Name",
                "description": "Person's name",
                "minLength": 1,
                "pii": True,
                "data_protection": "hashing_with_salt",
                "type": "string",
            },
            "encrypted_name": {
                "title": "Name",
                "description": "Person's name",
                "minLength": 1,
                "pii": True,
                "data_protection": "encryption",
                "type": "string",
            },
        },
    }

    PersonModel = deserialize_api_model(
        schema,
        data_key=KMSDataKey(
            encrypted=b"AQIDAHik8lwQCs0x+saDZMQiqX4qBzA8rULvhRcGOmlM/4r8pwHLOmfIyGXzyjA4wJKnov1iAAAAfjB8BgkqhkiG9w0BBwagbzBtAgEAMGgGCSqGSIb3DQEHATAeBglghkgBZQMEAS4wEQQM71std1NQj28B0KhJAgEQgDuiJh5bQGVUozpTaFeN/G76YOnbj5GKp9pFrGLKbv/crpr1Hg+m4eUpDt4u1ayqNgTn/XBTebbTBVUTMA==",
            plaintext=b"cIi6KuGE/fKCgykBZhOHQnIE9w9gZZ5STP1gkrM6AkY=",
        ),
        field_hash_salts={"hashed_name_with_salt": "some-salt"},
        model_validation_allow_extra_fields=False,
    )
    person = PersonModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "hashed_name": "yorrick",
            "hashed_name_with_salt": "yorrick",
            "encrypted_name": "yorrick",
            "age": 8888,
        }
    )

    assert person.age == 8888
    assert (
        person.hashed_name
        == "988e1efe6e5da2de624249296e30e803ca18233bd68a6daa427bc30ee3b3970c5ea2c920b00d538778126a0d7b2249857ad24a9e769a07046ff1f9323118af00"
    )
    assert (
        person.hashed_name_with_salt
        == "d5bd3594ccb26449fd35b46b2baa4968687d1d3429836e02185c9c0c07fae2c7967349e1da4e7c89861d6398bd4a8e74a059f1753c4aa0ff3575bbd4fd8aad5e"
    )
    assert len(person.encrypted_name) == 349
    assert len(person.encrypted_name.split(":")) == 2
    assert len(person.encrypted_name.split(":")[0]) == 248
    assert len(person.encrypted_name.split(":")[1]) == 100

    person2 = PersonModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "hashed_name": "yorrick",
            "hashed_name_with_salt": "yorrick",
            "encrypted_name": "yorrick",
            "age": 8888,
        }
    )
    # encryption is not deterministic
    assert person2.encrypted_name != person.encrypted_name

    serialized_person = json.loads(person.json())
    assert (
        serialized_person["hashed_name"]
        == "988e1efe6e5da2de624249296e30e803ca18233bd68a6daa427bc30ee3b3970c5ea2c920b00d538778126a0d7b2249857ad24a9e769a07046ff1f9323118af00"
    )
    assert (
        person.hashed_name_with_salt
        == "d5bd3594ccb26449fd35b46b2baa4968687d1d3429836e02185c9c0c07fae2c7967349e1da4e7c89861d6398bd4a8e74a059f1753c4aa0ff3575bbd4fd8aad5e"
    )
    assert len(serialized_person["encrypted_name"]) == 349
    assert serialized_person["age"] == 8888
    assert serialized_person["timestamp"] is not None
    assert len(serialized_person["event_id"]) == 36


def test_optional_fields_and_serialization(current_timestamp):
    TestModel = deserialize_api_model(
        {
            "event_name": "test_model",
            "fields": {
                "optional_field_with_none_default": {"type": "string", "default": None},
                "optional_field_with_default": {"type": "string", "default": "toto"},
                "mandatory_field": {"type": "string"},
            },
        },
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )

    DynamicTestModel = deserialize_store_model(
        serialize_store_model(TestModel),
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )
    obj = DynamicTestModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "event_name": "test_model",
            "mandatory_field": "tata",
        }
    )
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == "toto"
    assert obj.mandatory_field == "tata"

    with pytest.raises(ValidationError):
        DynamicTestModel.parse_obj(
            {"timestamp": current_timestamp, "event_name": "test_model"}
        )


def test_optional_fields_and_api_serialization(current_timestamp):
    TestModel = deserialize_api_model(
        {
            "event_name": "test_model",
            "fields": {
                "optional_field_with_none_default": {"type": "string", "default": None},
                "optional_field_with_default": {"type": "string", "default": "toto"},
                "mandatory_field": {"type": "string"},
            },
        },
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )

    obj = TestModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "event_name": "test_model",
            "mandatory_field": "tata",
        }
    )
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == "toto"
    assert obj.mandatory_field == "tata"

    with pytest.raises(ValidationError):
        TestModel.parse_obj(
            {"timestamp": current_timestamp, "event_name": "test_model"}
        )


def test_optional_fields_and_store_serialization(current_timestamp):
    class TestModel(TelemetryModel):
        optional_field_with_none_default: str = None
        optional_field_with_default = "toto"
        mandatory_field: str

    obj = TestModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "event_name": "test_model",
            "mandatory_field": "tata",
        }
    )
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == "toto"
    assert obj.mandatory_field == "tata"

    with pytest.raises(ValidationError):
        TestModel.parse_obj(
            {"timestamp": current_timestamp, "event_name": "test_model"}
        )

    serialized_model = serialize_store_model(TestModel)
    assert serialized_model == {
        "title": "TestModel",
        "type": "object",
        "properties": {
            "event_name": {
                "title": "Event Name",
                "description": "type of event, used as discriminator",
                "type": "string",
            },
            "optional_field_with_none_default": {
                "title": "Optional Field With None Default",
                "type": "string",
            },
            "mandatory_field": {"title": "Mandatory Field", "type": "string"},
            "optional_field_with_default": {
                "title": "Optional Field With Default",
                "default": "toto",
                "type": "string",
            },
        },
        "required": [
            "event_name",
            "mandatory_field",
        ],
        "additionalProperties": False,
    }

    DynamicTestModel = deserialize_store_model(
        serialized_model,
        data_key=None,
        field_hash_salts={},
        model_validation_allow_extra_fields=False,
    )
    obj = DynamicTestModel.parse_obj(
        {
            "timestamp": current_timestamp,
            "event_name": "test_model",
            "mandatory_field": "tata",
        }
    )
    assert obj.optional_field_with_none_default is None
    assert obj.optional_field_with_default == "toto"
    assert obj.mandatory_field == "tata"

    with pytest.raises(ValidationError):
        DynamicTestModel.parse_obj(
            {"timestamp": current_timestamp, "event_name": "test_model"}
        )


def test_model_difference_removed_properties():
    class OldAnimal(TelemetryModel):
        name: str = None
        teeth: Optional[int] = None

    class NewAnimal(TelemetryModel):
        name: str = None

    assert not ModelDifference(OldAnimal, NewAnimal).is_backward_compatible


def test_model_difference_updated_properties():
    class OldAnimal(TelemetryModel):
        name: str = Field(description="Animal's name")

    class NewAnimal(TelemetryModel):
        name: str = Field(description="name")

    assert ModelDifference(OldAnimal, NewAnimal).is_backward_compatible

    class NewAnimal2(TelemetryModel):
        name: int = Field(description="Animal's name")

    assert not ModelDifference(OldAnimal, NewAnimal2).is_backward_compatible

    # test that we allow mandatory => optionnal field update
    class NewAnimal3(TelemetryModel):
        name: str = Field(description="Animal's name", default=None)

    assert ModelDifference(OldAnimal, NewAnimal3).is_backward_compatible

    class NewAnimal4(TelemetryModel):
        name: str = Field(description="Animal's name", default=None)

    class NewAnimal5(TelemetryModel):
        name: str = Field(description="Animal's name")

    assert not ModelDifference(NewAnimal4, NewAnimal5).is_backward_compatible


def test_model_difference_added_properties():
    class OldAnimal(TelemetryModel):
        name: str = Field(description="Animal's name")

    class NewAnimal(TelemetryModel):
        name: str = Field(description="name")
        # null default should work
        age_with_null_default: int = Field(default=None)
        age_with_value_default: int = Field(default=-1)

    assert ModelDifference(OldAnimal, NewAnimal).is_backward_compatible

    class NewAnimal2(TelemetryModel):
        name: int = Field(description="Animal's name")
        age_mandatory: int

    assert not ModelDifference(OldAnimal, NewAnimal2).is_backward_compatible
