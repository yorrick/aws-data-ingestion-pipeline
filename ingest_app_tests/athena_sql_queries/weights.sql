drop table if exists main_telemetry.weights;

CREATE TABLE main_telemetry.weights
WITH (
    format = 'PARQUET',
    parquet_compression = 'SNAPPY',
    partitioned_by = ARRAY['day']
)
AS (

    SELECT
        build,
        session_id,
        players_in_session,
        host_type,
        connection_status,
        map_name,
        area_name,
        game_mode,
        switch_dockstate,
        platform,
        battery_level,
        COUNT(DISTINCT event_id) AS weight,
        day
    FROM
        main_telemetry.base
    GROUP BY
        day,
        build,
        session_id,
        players_in_session,
        host_type,
        connection_status,
        map_name,
        area_name,
        game_mode,
        switch_dockstate,
        platform,
        battery_level
)