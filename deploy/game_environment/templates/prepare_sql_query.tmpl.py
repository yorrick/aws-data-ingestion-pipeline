def handler(event, context):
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

