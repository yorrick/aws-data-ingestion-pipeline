-- identify which partitions needs to be compacted
-- parameterizable are table name, min day, and min file size
with file_info as (
    select day, hour, "$path" as path, "$file_size" as file_size, "$file_modified_time" as file_modified_time
    from "dev_telemetry"."ping"
    where day >= '2023-03-15'
    group by day, hour, "$path", "$file_size", "$file_modified_time"
), file_partition_info as (
    select
        day,
        hour,
        count(*) as file_count,
        sum(file_size) as total_file_size_in_bytes,
        -- less than 128MB is usually too small
        ceiling(cast(sum(file_size) as real) / cast(128 * 1024 * 1024 as real)) as ideal_file_count
    from file_info
    group by day, hour
)
select
    day,
    hour,
    cast(total_file_size_in_bytes as real) / cast(1024 as real) as total_file_size_in_kb,
    file_count,
    ideal_file_count
from file_partition_info
where file_count > ideal_file_count
order by (day, hour) desc;




drop table IF EXISTS `dev_test_compaction.ping_2023_03_15__17`;
CREATE TABLE "dev_test_compaction"."ping_2023_03_15__17"
WITH (
     format = 'JSON',
     write_compression = 'GZIP',
--      format = 'PARQUET',
--      write_compression = 'SNAPPY',
     external_location = 's3://insights-dev-dev-phxlabs-telemetry/compaction-tests/ping_2023_03_15__17/'
--      partitioned_by = ARRAY['day', 'hour']
)
AS SELECT *
FROM "dev_telemetry"."ping"
where day = '2023-03-15' and hour = 17;


select
    element_at(split("$path", '/'), -1),
    "$path",
    *
from "dev_test_compaction"."ping_2023_03_15__17";



ALTER TABLE `dev_telemetry.ping` DROP PARTITION (day = '2023-03-15', hour = 17);
ALTER TABLE `dev_telemetry.ping` ADD --IF NOT EXISTS
PARTITION (day = '2023-03-15', hour = 17) LOCATION 's3://insights-dev-dev-phxlabs-telemetry/compaction-tests/ping_2023_03_15__17/';



select
    element_at(split("$path", '/'), -1),
    "$path",
    *
from "dev_telemetry"."ping"
where day = '2023-03-15' and (hour = 17 or hour = 16);


-- reset partition
ALTER TABLE `dev_telemetry.ping` DROP PARTITION (day = '2023-03-15', hour = 17);
ALTER TABLE `dev_telemetry.ping` ADD --IF NOT EXISTS
PARTITION (day = '2023-03-15', hour = 17) LOCATION 's3://insights-dev-dev-phxlabs-telemetry/events-partitioned/ping/v2022-06-06_18-41-20.517877/day=2023-03-15/hour=17/';

-- check data
select
    element_at(split("$path", '/'), -1),
    "$path",
    *
from "dev_telemetry"."ping"
where day = '2023-03-15' and hour = 17;


