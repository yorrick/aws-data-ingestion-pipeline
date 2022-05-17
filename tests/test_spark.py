from datetime import datetime
from typing import List

from pydantic import Field

from api.models import TelemetryModel
from api.spark import model_to_spark_dataframe_schema


def test_model_to_spark_dataframe_schema():
    class TestModel(TelemetryModel):
        optional_field_with_none_default: str = None
        optional_field_with_default = 1
        mandatory_field: str
        field_with_description: datetime = Field(
            default=...,
            description="Some timestamp"
        )
        bool_field: bool
        list_field: List[str]

    spark_schema = model_to_spark_dataframe_schema(TestModel)

    assert spark_schema == {
      "fields": [
        {"name": "year", "type": "integer", "nullable": False, "metadata": {"description": "Partition column for year"}},
        {"name": "month", "type": "integer", "nullable": False, "metadata": {"description": "Partition column for year"}},
        {"name": "day", "type": "integer", "nullable": False, "metadata": {"description": "Partition column for year"}},
        {"name": "hour", "type": "integer", "nullable": False, "metadata": {"description": "Partition column for year"}},

        {"name": "event_id", "type": "string", "nullable": False, "metadata": {"description": "TODO"}},
        {"name": "event_name", "type": "string", "nullable": False, "metadata": {"description": "TODO"}},

        {"name": "timestamp", "type": "timestamp", "nullable": False, "metadata": {"description": "TODO"}},
        {"name": "version", "type": "string", "nullable": False, "metadata": {"description": "TODO"}},

        {"name": "optional_field_with_none_default", "type": "string", "nullable": True, "metadata": {"description": "TODO"}},
        {"name": "optional_field_with_default", "type": "integer", "nullable": True, "metadata": {"description": "TODO"}},
        {"name": "mandatory_field", "type": "string", "nullable": False, "metadata": {"description": "TODO"}},
        {"name": "field_with_description", "type": "timestamp", "nullable": False, "metadata": {"description": "Some timestamp"}},
        {"name": "bool_field", "type": "boolean", "nullable": False, "metadata": {"description": "TODO"}},
        {"name": "list_field", "type": "boolean", "nullable": False, "metadata": {"description": "TODO"}},
        {"name": "languagesAtSchool", "nullable": True, "type": {"containsNull": True, "elementType": "string", "type": "array"}, "metadata": {"description": "TODO"}}
      ],
      "type": "struct"
    }

