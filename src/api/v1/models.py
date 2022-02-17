from pydantic import BaseModel, Field
from typing_extensions import Literal
from typing import Optional


class LivingBeing(BaseModel):


    class Config:
        extra = 'forbid'
        allow_mutation = False


# TODO add timestamps and UUIDs
class Person(BaseModel):
    event_name: Literal['person'] = 'person'
    # name: str
    age: Optional[int] = None

    name: str = Field(
        default=...,  # Field is required
        description="Person's name",
        min_length=1,  # No empty strings
        pii=True,
    )

    class Config:
        extra = 'forbid'
        allow_mutation = False


class Animal(BaseModel):
    event_name: Literal['animal'] = 'animal'
    name: str
    teeth: Optional[int] = None

    class Config:
        extra = 'forbid'
        allow_mutation = False



from pydantic import create_model_from_typeddict, create_model, create_model_from_namedtuple
# https://github.com/koxudaxi/datamodel-code-generator

if __name__ == "__main__":
    # print(f'{Animal.schema_json(indent=2)}')

    animal_json_schema = {
        "title": "Animal",
        "type": "object",
        "properties": {
            "event_name": {
                "title": "Event Name",
                "default": "animal",
                "enum": ["animal"],
                "type": "string"
            },
            "name": {
                "title": "Name",
                "type": "string"
            },
            "teeth": {
                "title": "Teeth",
                "type": "integer"
            }
        },
        "required": ["name"]
    }

    # DynamicAnimal = create_model('DynamicAnimal', __base__=BaseModel, **animal_json_schema["properties"])
    # print(create_model('DynamicAnimal', __base__=BaseModel, name=(str, ...), teeth=(int, 0)).schema_json(indent=2))

    # TODO once in python 3.10, use pattern matching
    def to_type(string_type):
        if string_type == "string":
            return str
        elif string_type == "integer":
            return int
        else:
            raise NotImplementedError()

    def to_field_config(properties, required):
        if "default" in properties:
            return (to_type(properties["type"]), properties["default"])
        elif not required:
            return (to_type(properties["type"]), None)
        else:
            return (to_type(properties["type"]), ...)

    field_config = {field_name: to_field_config(properties, field_name in animal_json_schema["required"])
                    for field_name, properties in animal_json_schema["properties"].items()}

    # print(field_config)

    DynamicAnimal = create_model('DynamicAnimal', __base__=BaseModel, **field_config)

    # print(DynamicAnimal)
    # print(DynamicAnimal.schema_json(indent=2))
    print(Animal.schema_json(indent=2))
    print('--------------------')
    print(DynamicAnimal.schema_json(indent=2))

    # d = {"strategy": {"name": "test_strat2", "periods": 10}}
    # Strategy = create_model("Strategy", **d["strategy"])
    # print(Strategy.schema_json(indent=2))
