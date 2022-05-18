from datetime import datetime
from typing import List

from botocore.config import Config
from pydantic import Field

from api.models import TelemetryModel
from api.spark import create_spark_schema_from_glue_table


# def test_model_to_spark_dataframe_schema():
#     class TestModel(TelemetryModel):
#         optional_field_with_none_default: str = None
#         optional_field_with_default = 1
#         mandatory_field: str
#         field_with_description: datetime = Field(
#             default=...,
#             description="Some timestamp"
#         )
#         bool_field: bool
#         list_field: List[str]
#
#     spark_schema = model_to_spark_dataframe_schema(TestModel)
#
#     assert spark_schema == {
#       "fields": sorted([
#         {"name": "year", "type": "integer", "nullable": False, "metadata": {"description": "Timestamp's year, used for partitioning"}},
#         {"name": "month", "type": "integer", "nullable": False, "metadata": {"description": "Timestamp's month, used for partitioning"}},
#         {"name": "day", "type": "integer", "nullable": False, "metadata": {"description": "Timestamp's day, used for partitioning"}},
#         {"name": "hour", "type": "integer", "nullable": False, "metadata": {"description": "Timestamp's hour, used for partitioning"}},
#
#         {"name": "event_id", "type": "string", "nullable": False, "metadata": {"description": "Unique identifier for the event (defaults to a uuid)"}},
#         {"name": "event_name", "type": "string", "nullable": False, "metadata": {"description": "type of event, used as discriminator"}},
#
#         {"name": "timestamp", "type": "string", "nullable": False, "metadata": {"description": "The UTC timestamp of the event (defaults to time this event was received)"}},
#         {"name": "version", "type": "string", "nullable": False, "metadata": {"description": "Model's version"}},
#
#         {"name": "optional_field_with_none_default", "type": "string", "nullable": True, "metadata": {"description": None}},
#         {"name": "optional_field_with_default", "type": "integer", "nullable": True, "metadata": {"description": None}},
#         {"name": "mandatory_field", "type": "string", "nullable": False, "metadata": {"description": None}},
#         {"name": "field_with_description", "type": "string", "nullable": False, "metadata": {"description": "Some timestamp"}},
#         {"name": "bool_field", "type": "boolean", "nullable": False, "metadata": {"description": None}},
#         {"name": "list_field", "nullable": False, "type": {"containsNull": False, "elementType": "string", "type": "array"}, "metadata": {"description": None}}
#       ], key=lambda f: f["name"]),
#       "type": "struct"
#     }


def test_create_spark_schema_from_glue_table():
    glue_schema = {
      "Name": "client_performance",
      "DatabaseName": "dev_telemetry",
      "Description": "",
      "Owner": "PHX Insights",
      "CreateTime": "2022-05-11T11:12:57-04:00",
      "UpdateTime": "2022-05-17T09:13:17-04:00",
      "Retention": 0,
      "StorageDescriptor": {
        "Columns": [
          {
            "Name": "timestamp",
            "Type": "string",
            "Comment": "The UTC timestamp of the event (defaults to time this event was received)"
          },
          {
            "Name": "event_id",
            "Type": "string",
            "Comment": "Unique identifier for the event (defaults to a uuid)"
          },
          {
            "Name": "event_name",
            "Type": "string",
            "Comment": "Event discriminator"
          },
          {
            "Name": "server_id",
            "Type": "string",
            "Comment": "Primary key to uniquely identify server"
          },
          {
            "Name": "pos_x",
            "Type": "float",
            "Comment": "X position of the character in the current map"
          },
          {
            "Name": "players_in_session",
            "Type": "array<string>",
            "Comment": "The player IDs in this session"
          },
          {
            "Name": "net_in_packets_lost",
            "Type": "int",
            "Comment": "Total incoming packets lost"
          },
          {
              "Name": "succeeded",
              "Type": "boolean",
              "Comment": "1: connection succeeded, 0: connection failed"
          },
          {
            "Name": "version",
            "Type": "string",
            "Comment": "Event type version"
          }
        ],
        "Location": "s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/client_performance/v2022-05-13_15-09-46/",
        "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
        "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
        "Compressed": False,
        "NumberOfBuckets": 0,
        "SerdeInfo": {
          "SerializationLibrary": "org.openx.data.jsonserde.JsonSerDe"
        },
        "SortColumns": [],
        "StoredAsSubDirectories": False
      },
      "PartitionKeys": [
        {
          "Name": "year",
          "Type": "int",
          "Comment": "Partition key for year"
        },
        {
          "Name": "month",
          "Type": "int",
          "Comment": "Partition key for month"
        },
        {
          "Name": "day",
          "Type": "int",
          "Comment": "Partition key for day"
        }
      ],
      "TableType": "EXTERNAL_TABLE",
      "Parameters": {
        "projection.day.digits": "2",
        "projection.day.range": "01,31",
        "projection.day.type": "integer",
        "projection.enabled": "true",
        "projection.month.digits": "2",
        "projection.month.range": "01,12",
        "projection.month.type": "integer",
        "projection.year.digits": "4",
        "projection.year.range": "2022,2024",
        "projection.year.type": "integer",
        "storage.location.template": "s3://insights-dev-dev-phxlabs-telemetry/events-partitioned/client_performance/v2022-05-13_15-09-46/${year}/${month}/${day}/"
      },
      "CreatedBy": "arn:aws:sts::185932304500:assumed-role/AWSReservedSSO_AWSAdministratorAccess_a02738e7b0b00ba0/yjansen",
      "IsRegisteredWithLakeFormation": False,
      "CatalogId": "185932304500"
    }

    spark_schema = create_spark_schema_from_glue_table(glue_schema)

    assert spark_schema == {
      "fields": sorted([
        {"name": "year", "type": "integer", "nullable": False,
         "metadata": {"description": "Partition key for year"}},
        {"name": "month", "type": "integer", "nullable": False,
         "metadata": {"description": "Partition key for month"}},
        {"name": "day", "type": "integer", "nullable": False,
         "metadata": {"description": "Partition key for day"}},
        # {"name": "hour", "type": "integer", "nullable": False,
        #  "metadata": {"description": "Timestamp's hour, used for partitioning"}},

        {"name": "event_id", "type": "string", "nullable": False,
         "metadata": {"description": "Unique identifier for the event (defaults to a uuid)"}},
        {"name": "event_name", "type": "string", "nullable": False,
         "metadata": {"description": "Event discriminator"}},

        {"name": "timestamp", "type": "string", "nullable": False,
         "metadata": {"description": "The UTC timestamp of the event (defaults to time this event was received)"}},
        {"name": "version", "type": "string", "nullable": False, "metadata": {"description": "Event type version"}},

        {"name": "server_id", "type": "string", "nullable": True, "metadata": {"description": "Primary key to uniquely identify server"}},
        {"name": "pos_x", "type": "float", "nullable": True, "metadata": {"description": "X position of the character in the current map"}},
        {"name": "players_in_session", "nullable": True, "type": {"containsNull": False, "elementType": "string", "type": "array"}, "metadata": {"description": "The player IDs in this session"}},
        {"name": "net_in_packets_lost", "type": "integer", "nullable": True, "metadata": {"description": "Total incoming packets lost"}},
        {"name": "succeeded", "type": "boolean", "nullable": True, "metadata": {"description": "1: connection succeeded, 0: connection failed"}},
      ], key=lambda f: f["name"]),
      "type": "struct"
    }
