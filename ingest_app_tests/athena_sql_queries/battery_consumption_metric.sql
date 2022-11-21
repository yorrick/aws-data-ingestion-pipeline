drop table if exists main_telemetry.battery_consumption_metric;

CREATE TABLE main_telemetry.battery_consumption_metric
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
        AVG(battery_delta) AS avg_battery_delta,
        day
    FROM
      (
        SELECT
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
            battery_level,
            player_id,

            MIN(battery_pct),
            MAX(battery_pct),
            MIN(battery_pct) - MAX(battery_pct) AS battery_delta

        FROM main_telemetry.base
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
            battery_level,
            player_id
      )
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