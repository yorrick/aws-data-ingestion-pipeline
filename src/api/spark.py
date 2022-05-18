import re


INTERNAL_COLUMNS = {"timestamp", "event_id", "event_name", "version"}

ARRAY_TYPE_RE = re.compile(r"array<(.+)>")

GLUE_TO_SPARK_TYPES_MAPPING = {
    "string": "string",
    "timestamp": "timestamp",
    "float": "float",
    "int": "integer",
    "boolean": "boolean",
    "array": "array",
}


def create_spark_schema_from_glue_table(glue_schema: dict) -> dict:
    glue_schema_by_column_name = {column["Name"]: column for column in glue_schema["StorageDescriptor"]["Columns"]}

    fields = [{"name": "timestamp", "type": "string", "nullable": False,
               "metadata": {"description": glue_schema_by_column_name["timestamp"]["Comment"]}},
              {"name": "event_name", "type": "string", "nullable": False,
               "metadata": {"description": glue_schema_by_column_name["event_name"]["Comment"]}},
              {"name": "event_id", "type": "string", "nullable": False,
               "metadata": {"description": glue_schema_by_column_name["event_id"]["Comment"]}},
              {"name": "version", "type": "string", "nullable": False,
               "metadata": {"description": glue_schema_by_column_name["version"]["Comment"]}}]

    for name, column in glue_schema_by_column_name.items():
        if name in INTERNAL_COLUMNS:
            pass
        else:
            fields.append({
                "name": name,
                "type": to_spark_type(column["Type"]),
                # unfortunately glue table definitions do not contain this info
                "nullable": True,
                "metadata": {"description": column.get("Comment")}
            })

    for partition_key in glue_schema["PartitionKeys"]:
        fields.append({
            "name": partition_key["Name"],
            "type": to_spark_type(partition_key["Type"]),
            # unfortunately glue table definitions do not contain this info
            "nullable": False,
            "metadata": {"description": partition_key.get("Comment")}
        })

    return {
        "fields": sorted(fields, key=lambda f: f["name"]),
        "type": "struct"
    }


def to_spark_type(glue_type: str) -> dict:
    if match := re.search(ARRAY_TYPE_RE, glue_type):
        items_type = match.group(1)
        return {"containsNull": False, "elementType": GLUE_TO_SPARK_TYPES_MAPPING[items_type], "type": "array"}

    return GLUE_TO_SPARK_TYPES_MAPPING[glue_type]
