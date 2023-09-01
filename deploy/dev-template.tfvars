log_level                             = "INFO"
api_gateway_log_level                 = "INFO"
lambda_reserved_concurrent_executions = -1
availability_zones                    = ["a"]
models_client_caching_ttl_in_seconds  = 15
aggregated_record_max_size_in_bytes   = 512000
# TODO this is for game account level
#concurrent_lambda_executions_quota    = 1000
firehose_buffer_size_in_mb            = 64
firehose_buffer_size_in_seconds       = 60
allow_event_id_override               = true
airflow_log_level                     = "INFO"

# in dev / integration phase, products often send bad data, so we need to have some tolerance
events_api_allowed_422_rate = 10
events_api_allowed_422_rate_min_sample_size = 20
# should not happen in dev
events_api_allowed_429_rate = 0
# should not happen in dev
events_api_allowed_5xx_rate = 0
telemetry_api_5xx_rate_min_sample_size = 5

# we use p60 in dev so we ignore data when there's less than 25 data points during the evaluation period
# (see "Percentile-based CloudWatch alarms and low data samples" in https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html)
events_api_latency_percentile = "p60"
events_api_latency_threshold = 300

s3_backups_enabled = false

create_canaries = false
config_caching_ttl_in_seconds = 5
