variable "availability_zones" {
  description = "Name of availability zones to use. For High Availability, use at least 2."
  type        = list(string)
  default = ["a", "b"]

  validation {
    condition     = length(var.availability_zones) >= 1 && length(var.availability_zones) <= 3
    error_message = "You must define at least 2 availability zones and at most 3."
  }
}

variable "exports_output_prefix" {
  type = string
  description = "Output prefix on S3 bucket for exports"
  default = "athena-results/prod/tables/exports"
}

variable "output_prefix" {
  type = string
  description = "Output prefix on S3 bucket, must start with \"events-partitioned\" so data is backed up"
  default = "events-partitioned"
}

variable "error_output_prefix" {
  type = string
  description = "Output prefix on S3 bucket for Firehose errors, must start with \"events-partitioned\" so data is backed up"
  default = "events-partitioned-errors"
}

variable "partition_data_by_ingest_timestamp" {
  type = bool
  description = "Whether to partition data by ingest timestamp"
  default = false
}

variable "environment_region" {
  description = "Region where environment is deployed"
}

variable "environment_name" {
  description = "Name of environment, same as TF workspace"
}

variable "dbt_whitelabel" {
  description = "Whether or not to run whitelabels in DBT"
  default = true
}

variable "dbt_exports_enabled" {
  description = "Whether to enable external integration DBT exports"
  type = bool
  default = false
}

variable "run_dbt_tests" {
  description = "Whether or not to run DBT tests"
  type = bool
  default = false
}

variable "product_name" {
  description = "Name of product (can be a game, but also a service or other)"
}

variable "account_type" {
  description = "Type of account, e.g. dev, prod"
  type = string
  validation {
    condition     = contains(["dev", "prod"], var.account_type)
    error_message = "Account type must be one of dev or prod."
  }
}

variable "response_plan_type" {
  description = "internal, phoenix_facing or client_facing"
  type = string
  validation {
    condition     = contains(["internal", "phoenix_facing", "client_facing"], var.response_plan_type)
    error_message = "response_plan_type must be internal, phoenix_facing or client_facing."
  }
}

# TODO rename this into TF state region
variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "backup_region" {
  description = "Region that hosts backups"
  default = "us-west-2"
}

variable "game_account_remote_state_bucket" {
  description = "S3 bucket where game account remote state is stored"
}

variable "log_level" {
  default = "WARNING"
}

variable "api_gateway_log_level" {
  default = "ERROR"
}

variable "kinesis_retries_stop_after_in_seconds" {
  default = 20
  type = number
}

variable "kinesis_max_records_per_put" {
  default = 500
  type = number
}

variable "models_client_caching_ttl_in_seconds" {
  default = 60
  type = number
}

variable "config_caching_ttl_in_seconds" {
  default = 60
}

variable "enable_lambda_insights" {
  description = "Whether to enable Lambda Insights (gives information about CPU/Memory/Network usage); creates 8 metrics per function ($2.40 / month / function), and logs 1KB per invocation (~$0.52 / million invocations)"
  default = false
  type = bool
}

variable "allow_event_id_override" {
  description = "Whether we allow clients to force values for event_id"
  default     = false
  type        = bool
}

variable "lock_telemetry_models" {
  description = "Whether we block model changes"
  default     = false
  type        = bool
}

variable "model_validation_allow_extra_fields" {
  description = "Whether we allow extra fields in models"
  default     = false
  type        = bool
}

variable "error_logging_mode" {
  description = "Logging mode for errors, can be \"ALWAYS\" or \"ONLY_IF_XRAY_SAMPLED\""
  default     = "ONLY_IF_XRAY_SAMPLED"
  type        = string
  validation {
    condition     = contains(["ALWAYS", "ONLY_IF_XRAY_SAMPLED"], var.error_logging_mode)
    error_message = "error_logging_mode must be ALWAYS or ONLY_IF_XRAY_SAMPLED."
  }
}

variable "aggregated_record_max_size_in_bytes" {
  description = "Maximum size of a Kinesis aggregated record in bytes, 0 to disable record aggregation. See https://docs.aws.amazon.com/streams/latest/dev/kpl-with-firehose.html"
  default     = 0
  type        = number
}

variable "lambda_reserved_concurrent_executions" {
  default = -1
}

variable "gb_scanned_cutoff_per_query" {
  default = 1
}

variable "enable_kinesis_shard_level_metrics" {
  description = "Whether to enable Kinesis shard level metrics. This is useful for debugging, but can be expensive when lots of shards are used"
  default = false
  type = bool
}

variable "firehose_buffer_size_in_mb" {
  default = 64
}

variable "firehose_buffer_size_in_seconds" {
  default = 60
}

variable "firehose_partitioning_retry_duration" {
  default = 300
}

variable "data_compression_format" {
  default = "GZIP"
}

variable "api_stage_name" {
  description = "API Gateway stage name. Also used to configure FastAPI (https://fastapi.tiangolo.com/advanced/behind-a-proxy/). Must remain the same as ingest_api_stage_name at account level"
  default = "prod"
}

variable "phx_vpn_cidrs" {
  default = {
    "BBY office" = "135.84.178.32/28"
    "VAN DC" = "23.161.176.0/24"
    "MTL office" = "50.21.172.160/29"
  }
}

# https://support.google.com/datastudio/answer/11377200?hl=en#notes&zippy=%2Cin-this-article%2Cshow-the-list-of-ip-addresses
variable "google_data_studio_cidrs" {
  default = ["142.251.74.0/23", "74.125.0.0/16"]
}

# https://docs.aws.amazon.com/quicksight/latest/user/regions.html
variable "aws_quicksight_cidrs" {
  default = ["52.23.63.224/27"]
}

variable "redshift_extra_whitelisted_ips" {
  default = []
  type = list(string)
  description = "Extra whitelisted IPs for Redshift. Must be given as ./deploy/game_environment.py apply --var redshift_extra_whitelisted_ips '[\"<ip-label-for-tracability>#11.22.33.44\"]'"
}

variable "default_monitoring_period_in_seconds" {
  description = "Default monitoring period for Cloudwatch alarms, in seconds"
  default = 300
  type = number
}

variable "telemetry_api_latency_monitoring_period_in_seconds" {
  description = "API latency monitoring period for Cloudwatch alarms, in seconds"
  default = 900
  type = number
}

variable "create_redshift_resources" {
  description = "Whether to create Redshift resources"
  default     = false
  type        = bool
}

variable "use_athena_v3" {
  description = "Whether to use Athena v3. If false, Athena v2 will be used"
  default     = false
  type        = bool
}

variable "force_data_studio_user_recreation" {
  description = "Whether to force destroy/create of Data Studio user in Redshift"
  default     = false
  type        = bool
}

variable "force_data_studio_user_recreation_value" {
  description = "UUID value to force Data Studio user re-creation in Redshift"
  default = "not set"
}

variable "force_redshift_processed_external_schema_recreation" {
  description = "Whether to force destroy/create of Redshift external schemas"
  default     = false
  type        = bool
}

variable "force_redshift_processed_external_schema_recreation_value" {
  description = "UUID value to force external schemas re-creation in Redshift"
  default = "not set"
}

variable "redshift_data_studio_user_name" {
  default = "data_studio"
}

variable "create_ecs_resources" {
  description = "Whether to create ECS resources"
  default     = false
  type        = bool
}

variable "create_ssm_ressources_for_private_subnets_without_internet_access" {
  description = "For SSM sessions manager to work in private subnets without internet access, we need VPC endpoints to access SSM services"
  default     = false
  type        = bool
}

variable "s3_backups_enabled" {
  description = "Whether to enable S3 backups, should be set to true in production"
  default     = false
  type        = bool
}

variable "validate_acm_certificate" {
  description = "Whether to ACM certificate validation (should not be set to true until NS records have been updated in master account)"
  default     = false
  type        = bool
}

variable "master_account_hosted_zone_name" {
  description = "Hosted zone name of master account. We do not read that value from master account TF state because we do not want member/game accounts to have access to master account"
  default = "telemetry.phxservices.net"
}

#variable "s3_backups_object_lock_in_days" {
#  description = "Number of days objects are locked in S3 backups bucket. TODO document what changes when this is changed"
#  default = 1
#}

variable "events_api_allowed_422_rate" {
  description = "Allowed 422 rate for events API"
}

variable "events_api_allowed_422_rate_min_sample_size" {
  description = "If sum of queries is below that value during the monitoring period, we do not consider 422 rate"
}

variable "telemetry_api_5xx_rate_min_sample_size" {
  description = "If sum of queries is below that value during the monitoring period, we do not consider 5xx rate"
}

variable "events_api_allowed_429_rate" {
  description = "Allowed 429 rate for events API"
}

variable "events_api_allowed_5xx_rate" {
  description = "Allowed 5xx rate for events API in percent (0-100)"
}

variable "events_api_latency_percentile" {
  description = "Latency percentile for events API, like p60 for dev or p95 for prod"
}

variable "events_api_latency_threshold" {
  description = "Latency threshold for events API"
}

variable "ops_account_id" {
  description = "Account ID of ops account"
  default = "899095441857"
}

variable "analytics_account_id" {
  description = "Account ID of analytics account"
  default = "699244842232"
}

variable "artifacts_bucket_prefix" {
  description = "Prefix for artifacts bucket in Ops account"
  default = "phxlabs-ops-telemetry-artifacts"
}

variable "ingest_app_bootstrap_zip_file_name" {
  description = "Name of zip file containing bootstrap code for ingest app"
  default = "artifacts/ingest_app/ccc6d6bcf94baabd9cc6c8f6746d708a64f8a265.zip"
}

locals {
  ingest_app_bootstrap_layer_arn = "arn:aws:lambda:us-east-1:${var.ops_account_id}:layer:006bf0f68a57a144d9235baac8e1a1f8f13de035db6b6c4fe03d8c36fa4691f0-telemetry_libs:6"
}

variable "partition_manager_app_bootstrap_zip_file_name" {
  description = "Name of zip file containing bootstrap code for partition manager app"
  default = "artifacts/glue_partition_manager/partition_manager-ccc6d6bcf94baabd9cc6c8f6746d708a64f8a265.zip"
}

variable "create_canaries" {
  description = "Whether to create canaries"
  default     = false
  type        = bool
}

variable "allow_analytics_qs_access" {
  description = "Whether to allow access to glue catalog and s3 bucket to our analytics account"
  default     = false
  type        = bool
}

variable "operation_ou_id" {
  description = "ID of Operations OU"
  default = "ou-b7kz-0x1eogq0"
}

variable "protect_telemetry_api_with_waf" {
  description = "Whether to protect telemetry API with WAF"
  default     = false
  type        = bool
}

variable "protect_telemetry_api_with_waf_test" {
  description = "Whether to protect telemetry API with WAF test, for testing purposes"
  default     = false
  type        = bool
}

variable "dbt_cron_schedule_expression" {
  description = "Cron or rate expression for DBT (PST timezone)"
  # every day at 1am
  default     = "cron(00 01 * * ? *)"
  type        = string
}

variable "dbt_query_execution_monitoring_targets" {
  description = "Table names for which we want to monitor query execution time"
  default     = []
  type        = list(string)
}

variable "use_dynamic_configuration_for_telemetry_api" {
  description = "Whether to use AppConfig for telemetry API configuration"
  default     = true
  type        = bool
}

variable "telemetry_contains_pii" {
  description = "Determines whether to tag telemetry resources as containing pii, excluding access by non-Admins"
  default     = true
  type        = bool
}

variable "create_gcp_connection" {
  description = "Should we create a connection to GCP?"
  default     = false
  type        = bool
}

variable "google_auds" {
  description = "Audience values for GCP connection"
  default     = ["999999999999999"]
  type        = list(string)
}


locals {
  operations_ou_path = "${data.aws_organizations_organization.current.id}/*/${var.operation_ou_id}/*"

  analytics_qs_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/service-role/aws-quicksight-service-role-v0"
  hex_user_arn = "arn:aws:iam::${var.analytics_account_id}:user/HexUser"
  analytics_sso_admin_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_4c11a3897e121a37"
  analytics_power_user_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSPowerUserAccess_a090743f984f55cf"

  curr_acct_id = data.aws_caller_identity.current.account_id

  response_plan_types = ["internal", "phoenix_facing", "client_facing"]

  response_plans = {
    "data_loss_response_plan_arn" = {
      for response_plan_type in local.response_plan_types:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-data-loss-response-plan"
    },
    service_degradation_response_plan_arn = {
      for response_plan_type in ["phoenix_facing", "client_facing"]:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-service-degradation-response-plan"
    },
    data_not_ready_for_processing_response_plan_arn = {
      for response_plan_type in ["phoenix_facing", "client_facing"]:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-data-not-ready-for-processing-response-plan"
    },
    data_processing_failed_response_plan_arn = {
      for response_plan_type in ["phoenix_facing", "client_facing"]:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-data-processing-failed-response-plan"
    },
    data_processing_dbt_query_execution_issue_response_plan_arn = {
      for response_plan_type in ["phoenix_facing", "client_facing"]:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-data-processing-dbt-query-execution-issue-response-plan"
    },
  }
}

output "response_plans" {
  value = local.response_plans
}

variable "glue_partition_manager_maximum_concurrency" {
  description = "Maximum concurrency for partition manager"
  default = 5
}
