drop table if exists main_telemetry.base;

CREATE TABLE main_telemetry.base
WITH (
    format = 'PARQUET',
    parquet_compression = 'SNAPPY',
    partitioned_by = ARRAY['day']
)
AS (
    SELECT
        -- Segmentations (buckets to be filtered by: second-step aggregation of metrics)
        a.build,
        a.session_id,
        cardinality(players_in_session) AS players_in_session,
        COALESCE(a.host_type, 'unknown') AS host_type,
        COALESCE(CAST(b.succeeded AS varchar), 'unknown') AS connection_status,
        a.map_name,
        a.area_name,
        COALESCE(a.game_mode, 'unknown') AS game_mode,
        COALESCE(CAST(a.switch_dockstate AS varchar), 'unknown') AS switch_dockstate,
        a.platform,
        CASE
            WHEN a.battery_pct BETWEEN 0.70 AND 0.100 AND a.switch_dockstate = 0 THEN 'high'
            WHEN a.battery_pct BETWEEN 0.31 AND 0.69 AND a.switch_dockstate = 0 THEN 'med'
            WHEN a.battery_pct BETWEEN 0.0 AND 0.30 AND a.switch_dockstate = 0 THEN 'low'
            ELSE 'unknown'
        END AS battery_level,

        -- Individual IDs (first-step aggregation of metrics)
        a.player_id,
        a.event_id,

        -- Metrics
        a.fps,
        a.total_gamethreadtime,
        a.total_gputime,
        a.total_renderthreadtime,
        a.audio_thread_time,
        a.battery_pct,
        a.avg_lag * 1000 AS avg_lag, -- display lag in milliseconds instead of in seconds
        a.net_in_bytes_per_second,
        a.net_out_bytes_per_second,
        a.net_in_packets_lost,
        a.net_out_packets_lost,
        b.loading_time,
        date(a.timestamp) AS day
    FROM
        main_telemetry.client_performance a
    LEFT JOIN
        main_telemetry.client_connection_result b
    ON
        a.server_id = b.server_id AND
        a.session_id = b.session_id AND
        a.player_id = b.player_id AND
        a.character_id = b.character_id AND
        a.build = b.build AND
        a.platform = b.platform AND
        a.map_name = b.map_name
        AND
        a.game_mode = b.game_mode
)