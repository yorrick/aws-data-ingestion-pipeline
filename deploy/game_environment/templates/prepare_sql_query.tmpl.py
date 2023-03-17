def handler(event, context):
    query_type = event["query_type"]

    if query_type == "identify_partitions":
        table_name = event["table_name"]
        day = event["day"]
        file_size_in_mb = event["file_size_in_mb"]

        query = f"""
            with file_info as (
                select day, hour, "$path" as path, "$file_size" as file_size, "$file_modified_time" as file_modified_time
                from {table_name}
                where day = '{day}'
                group by day, hour, "$path", "$file_size", "$file_modified_time"
            ), file_partition_info as (
                select
                    day,
                    hour,
                    count(*) as file_count,
                    sum(file_size) as total_file_size_in_bytes,
                    cast(ceiling(cast(sum(file_size) as real) / cast({file_size_in_mb} * 1024 * 1024 as real)) as integer) as ideal_file_count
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

        return {
            "query": query
        }
    elif query_type == "format_run_data_compaction_result":
        # TODO use first row to get column names and be more explicit about the columns we want
        partitions = event["result_set"]["Rows"][1:]
        return {
            "table_name": event["table_name"],
            "partitions": [
                {
                    "day": row["Data"][0]["VarCharValue"],
                    "hour": row["Data"][1]["VarCharValue"],
                    "file_number": row["Data"][4]["VarCharValue"],
                }
                for row in partitions
            ]
        }

    elif query_type == "run_data_compaction":
        table_name = event["table_name"]
        day = event["day"]
        hour = event["hour"]
        file_number = event["file_number"]

        query = f"""
            CREATE TABLE "da_1_test_compaction"."client_performance_2022_12_05__07"
            WITH (
                format = 'JSON',
                write_compression = 'GZIP',
                # TODO do not hardcode "v2022-12-07_19-05-47.458685"
                external_location = 's3://insights-dev-da-1-phxlabs-telemetry/events-compacted/{table_name}/v2022-12-07_19-05-47.458685/day={day}/hour={hour.rjust(2, "0")}/',
                -- bucketing by event_id (which is a random UUID) makes file size even, so data distribution is ideal
                bucketed_by = ARRAY['event_id'],
                bucket_count = {file_number}
            )
            AS SELECT *
            FROM {table_name}
            where day = {day} and hour = {hour}
        """

        return {
            "query": query
        }
    else:
        raise Exception(f"Unknown query type: {event['query_type']}")
