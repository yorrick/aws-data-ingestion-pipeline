-- noinspection SqlCurrentSchemaInspectionForFile

-- identify which partitions needs to be compacted
-- parameterizable are table name, min day, and min file size
with file_info as (
    select day, hour, "$path" as path, "$file_size" as file_size, "$file_modified_time" as file_modified_time
    from "da_1_telemetry"."client_performance"
    where day = '2022-12-05'
    group by day, hour, "$path", "$file_size", "$file_modified_time"
), file_partition_info as (
    select
        day,
        hour,
        count(*) as file_count,
        sum(file_size) as total_file_size_in_bytes,
        -- less than 128MB is usually too small
        cast(ceiling(cast(sum(file_size) as real) / cast(256 * 1024 * 1024 as real)) as integer) as ideal_file_count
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
order by (day, hour) desc;









-- reset partition
ALTER TABLE `da_1_telemetry.client_performance` DROP PARTITION (day = '2022-12-05', hour = 07);
ALTER TABLE `da_1_telemetry.client_performance` ADD --IF NOT EXISTS
PARTITION (day = '2022-12-05', hour = 07) LOCATION 's3://insights-dev-da-1-phxlabs-telemetry/events-partitioned/client_performance/v2022-12-07_19-05-47.458685/day=2022-12-05/hour=07/';


-- running this on 1067 files (3.9 GiB) took 5 m 29 s and resulted in 11 files (2.7 GiB) of ~250MB each
-- running this on 1067 files (3.9 GiB) took 2 m 45 s and resulted in 16 files (2.7 GiB) of ~175MB each (between 161.6MB and 182.7MB)
-- running this on 1067 files (3.9 GiB) took 1 m 23 s and resulted in 100 files
-- running this on 1067 files (3.9 GiB) took 1 m 23 s and resulted in 200 files
-- running this on 1067 files (3.9 GiB) took 1 m 23 s and resulted in 500 files
drop table IF EXISTS `da_1_test_compaction.client_performance_2022_12_05__07`;
CREATE TABLE "da_1_test_compaction"."client_performance_2022_12_05__07"
WITH (
    format = 'JSON',
    write_compression = 'GZIP',
    external_location = 's3://insights-dev-da-1-phxlabs-telemetry/events-compacted/client_performance/v2022-12-07_19-05-47.458685/day=2022-12-05/hour=07/',
    -- bucketing by event_id (which is a random UUID) makes file size even, so data distribution is ideal
    bucketed_by = ARRAY['event_id'],
    bucket_count = ${file_count}
)
AS SELECT *
FROM "da_1_telemetry"."client_performance"
where day = '2022-12-05' and hour = 07;


ALTER TABLE `da_1_telemetry.client_performance` DROP PARTITION (day = '2022-12-05', hour = 07);
-- link newly generated data to existing table (buckets will be ignored, it's just the data we use)
ALTER TABLE `da_1_telemetry.client_performance` ADD
PARTITION (day = '2022-12-05', hour = 07) LOCATION 's3://insights-dev-da-1-phxlabs-telemetry/events-compacted/client_performance/v2022-12-07_19-05-47.458685/day=2022-12-05/hour=07/';
-- drop the table (does not affect the data)
DROP TABLE `da_1_test_compaction.client_performance_2022_12_05__07`;






-- -- 41251000 in 2 m 45 s with 16 files, 21 s with 100 files
-- select count(*) from da_1_telemetry.client_performance where day = '2022-12-05' and hour = 07;
-- -- took forever (I stopped the query after 5m) with 16 files, same with 100 files
-- select * from da_1_telemetry.client_performance;




-- select
--     element_at(split("$path", '/'), -1),
--     "$path",
--     *
-- from "da_1_telemetry"."client_performance"
-- where day = '2022-12-05' and (hour = 07 or hour = 08);



-- check data
-- select
--     element_at(split("$path", '/'), -1),
--     "$path",
--     *
-- from "da_1_telemetry"."client_performance"
-- where day = '2022-12-05' and hour = 07;




CREATE TABLE "da_1_telemetry_compaction"."client_performance_2022-12-05__09"
WITH (
    format = 'JSON',
    write_compression = 'GZIP',
    external_location = 's3://insights-dev-da-1-phxlabs-telemetry/events-compacted/client_performance/v2022-12-07_19-05-47.458685/day=2022-12-05/hour=09/',
    -- bucketing by event_id (which is a random UUID) makes file size even, so data distribution is ideal
    bucketed_by = ARRAY['event_id'],
    bucket_count = 7
) AS
SELECT * FROM da_1_telemetry.client_performance where day = '2022-12-05' and hour = '09';

