log_level                             = "WARNING"
api_gateway_log_level                 = "ERROR"
lambda_reserved_concurrent_executions = -1
availability_zones                    = ["a", "b", "c"]
models_client_caching_ttl_in_seconds  = 900
aggregated_record_max_size_in_bytes   = 512000
# TODO this is for game account level
#concurrent_lambda_executions_quota    = 8000
firehose_buffer_size_in_mb            = 64
firehose_buffer_size_in_seconds       = 300
allow_event_id_override               = false
airflow_log_level                     = "WARNING"

# in prod, bad formatted events should not happen
events_api_allowed_422_rate = 0
events_api_allowed_422_rate_min_sample_size = 0
# can happen but will be retried in prod
events_api_allowed_429_rate = 5
# should not happen in prod
events_api_allowed_5xx_rate = 0
telemetry_api_5xx_rate_min_sample_size = 0

events_api_latency_percentile = "p95"
events_api_latency_threshold = 100

s3_backups_enabled = true
response_plan_type = "client_facing"

create_canaries = true
config_caching_ttl_in_seconds = 300

