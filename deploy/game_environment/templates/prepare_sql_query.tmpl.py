import os
from urllib.parse import urlparse

import boto3


GLUE_DATABASE_NAME = os.environ["GLUE_DATABASE_NAME"]
COMPACTION_GLUE_DATABASE_NAME = os.environ["COMPACTION_GLUE_DATABASE_NAME"]
EVENT_COMPACTED_S3_PREFIX = os.environ["EVENT_COMPACTED_S3_PREFIX"]


def handler(event, context):
    print(event)
    task_type = event["task_type"]

    if task_type == "generate_query_identify_partitions":
        return generate_query_identify_partitions(event)
    elif task_type == "format_result_identify_partitions":
        return format_result_identify_partitions(event)
    elif task_type == "generate_query_data_compaction_for_partition":
        return generate_query_data_compaction_for_partition(event)
    elif task_type == "delete_metadata_files_for_partition":
        return delete_metadata_files_for_partition(event)
    elif task_type == "generate_query_drop_existing_partition":
        return generate_query_drop_existing_partition(event)
    elif task_type == "generate_query_create_new_partition":
        return generate_query_create_new_partition(event)
    else:
        raise Exception(f"Unknown query type: {event['query_type']}")


def generate_query_identify_partitions(event):
    return f"""
        with file_info as (
            select day, hour, "$path" as path, "$file_size" as file_size, "$file_modified_time" as file_modified_time
            from {GLUE_DATABASE_NAME}.{event["table_name"]}
            where day = '{event["day"]}'
            group by day, hour, "$path", "$file_size", "$file_modified_time"
        ), file_partition_info as (
            select
                day,
                hour,
                count(*) as file_count,
                sum(file_size) as total_file_size_in_bytes,
                cast(ceiling(cast(sum(file_size) as real) / cast({event["file_size_in_mb"]} * 1024 * 1024 as real)) as integer) as ideal_file_count
            from file_info
            group by day, hour
        )
        select
            day,
            hour,
            cast(total_file_size_in_bytes as real) / cast(1024 * 1024 as real) as total_file_size_in_mb,
            file_count,
            ideal_file_count
        from file_partition_info
        where file_count > ideal_file_count
    """


def format_result_identify_partitions(event):
    # TODO use first row to get column names and be more explicit about the columns we want
    partitions = event["result_set"]["Rows"][1:]
    partitions = {
        # (day, hour): file_number
        (row["Data"][0]["VarCharValue"], row["Data"][1]["VarCharValue"].rjust(2, '0')): row["Data"][4]["VarCharValue"]
        for row in partitions
    }

    print(f"partitions {partitions}")

    partitions_to_get = [
        {"Values": partition}
        for partition in partitions.keys()
    ]

    glue = boto3.client("glue")
    glue_partition_info = {
        (info["Values"][0], info["Values"][1]): info["StorageDescriptor"]["Location"]
        for info in glue.batch_get_partition(
            DatabaseName=GLUE_DATABASE_NAME,
            TableName=event["table_name"],
            PartitionsToGet=partitions_to_get,
        )["Partitions"]
    }

    print(f"glue_partition_info {glue_partition_info}")

    for (day, hour), file_number in partitions.items():
        partitions[(day, hour)] = {
            "day": day,
            "hour": hour,
            "file_number": file_number,
            # TODO make sure data is not already compacted
            # TODO add a flag to force compaction? We would need to reset partitions values to "events-partitioned" before identifying partitions that need compaction
            "location": glue_partition_info[(day, hour)].replace("events-partitioned", EVENT_COMPACTED_S3_PREFIX),
        }

    return {"partitions": list(partitions.values())}


def generate_query_data_compaction_for_partition(event):
    table_name = event["table_name"]
    day = event["partition"]["day"]
    hour = event["partition"]["hour"]
    file_number = event["partition"]["file_number"]
    location = event["partition"]["location"]

    return f"""
        CREATE TABLE "{COMPACTION_GLUE_DATABASE_NAME}"."{table_name}_{day}__{hour}"
        WITH (
            format = 'JSON',
            write_compression = 'GZIP',
            external_location = '{location}',
            -- bucketing by event_id (which is a random UUID) makes file size even, so data distribution is ideal
            bucketed_by = ARRAY['event_id'],
            bucket_count = {file_number}
        )
        AS SELECT *
        FROM {GLUE_DATABASE_NAME}.{table_name}
        where day = '{day}' and hour = {int(hour)}
    """


def delete_metadata_files_for_partition(event):
    location_parts = urlparse(event["partition"]["location"])
    prefix = f"{location_parts.path.lstrip('/')}tables"
    print(f"Deleting metadata files in s3://{location_parts.netloc}/{prefix}")

    s3 = boto3.resource("s3")
    bucket = s3.Bucket(location_parts.netloc)
    result = bucket.objects.filter(Prefix=prefix).delete()

    # TODO check why response is a list of dicts
    if result[0].get("Errors"):
        raise Exception(f"Failed to delete metadata files: {result}")
    return result


def generate_query_drop_existing_partition(event):
    return f"""
        alter table {GLUE_DATABASE_NAME}.{event["table_name"]} drop partition (day = '{event["day"]}', hour = '{event["hour"]}')
    """


def generate_query_create_new_partition(event):
    return f"""
        ALTER TABLE `{GLUE_DATABASE_NAME}.{event["table_name"]}` ADD
        PARTITION (day = '{event["day"]}', hour = {event["hour"]}) 
        LOCATION '{event["location"]}'
    """
