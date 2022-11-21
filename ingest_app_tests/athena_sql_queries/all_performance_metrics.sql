drop table if exists main_telemetry.all_performance_metrics;

CREATE TABLE main_telemetry.all_performance_metrics
WITH (
    format = 'PARQUET',
    parquet_compression = 'SNAPPY',
    partitioned_by = ARRAY['day']
)
AS (
    WITH base AS
        (
            SELECT
                *
            FROM
                main_telemetry.base
            JOIN
                main_telemetry.weights
            USING
                (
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
            JOIN
                main_telemetry.battery_consumption_metric -- change this to make it dynamic
            USING
                (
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
        )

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

        MAX(weight)                     AS weight,
        MAX(fps)                        AS fps,
        MAX(total_gamethreadtime)       AS total_gamethreadtime,
        MAX(total_gputime)              AS total_gputime,
        MAX(total_renderthreadtime)     AS total_renderthreadtime,
        MAX(audio_thread_time)          AS audio_thread_time,
        MAX(avg_battery_delta)          AS avg_battery_delta,
        MAX(avg_lag)                    AS avg_lag,
        MAX(net_in_bytes_per_second)    AS net_in_bytes_per_second,
        MAX(net_out_bytes_per_second)   AS net_out_bytes_per_second,
        MAX(net_in_packets_lost)        AS net_in_packets_lost,
        MAX(net_out_packets_lost)       AS net_out_packets_lost,
        MAX(loading_time)               AS loading_time,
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
                weight,

                SUM(net_in_packets_lost) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level) AS net_in_packets_lost,
                SUM(net_out_packets_lost) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level) AS net_out_packets_lost,


                SUM(fps * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)                       AS fps,
                SUM(total_gamethreadtime * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)      AS total_gamethreadtime,
                SUM(total_gputime * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)             AS total_gputime,
                SUM(total_renderthreadtime * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)    AS total_renderthreadtime,
                SUM(audio_thread_time * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)         AS audio_thread_time,
                SUM(avg_battery_delta * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)         AS avg_battery_delta,
                SUM(avg_lag * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)                   AS avg_lag,
                SUM(net_in_bytes_per_second * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)   AS net_in_bytes_per_second,
                SUM(net_out_bytes_per_second * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)  AS net_out_bytes_per_second,
                SUM(loading_time * weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level), SUM(weight) OVER (PARTITION BY day, build, session_id, players_in_session, host_type, connection_status, map_name, area_name, game_mode, switch_dockstate, platform, battery_level)              AS loading_time
            FROM
                base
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