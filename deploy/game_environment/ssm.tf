# All parameters under "/environment/${var.environment_name}/terraform_variables/" are given to terraform
# as variables during apply

resource "aws_ssm_parameter" "environment_name" {
  name  = "/environment/${var.environment_name}/environment_name"
  type  = "String"
  value = var.environment_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "dbt_whitelabel" {
  name  = "/environment/${var.environment_name}/terraform_variables/dbt_whitelabel"
  type  = "String"
  value = var.dbt_whitelabel

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "product_name" {
  name  = "/environment/${var.environment_name}/terraform_variables/product_name"
  type  = "String"
  value = var.product_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "force_data_studio_user_recreation_value" {
  name  = "/environment/${var.environment_name}/terraform_variables/force_data_studio_user_recreation_value"
  type  = "String"
  value = local.force_data_studio_user_recreation_value

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "allow_analytics_qs_access" {
  name  = "/environment/${var.environment_name}/terraform_variables/allow_analytics_qs_access"
  type  = "String"
  value = var.allow_analytics_qs_access

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "log_level" {
  name  = "/environment/${var.environment_name}/terraform_variables/log_level"
  type  = "String"
  value = var.log_level

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "redshift_extra_whitelisted_ips" {
  count = length(var.redshift_extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/environment/${var.environment_name}/terraform_variables/redshift_extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.redshift_extra_whitelisted_ips)

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "lambda_reserved_concurrent_executions" {
  name  = "/environment/${var.environment_name}/terraform_variables/lambda_reserved_concurrent_executions"
  type  = "String"
  value = var.lambda_reserved_concurrent_executions

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "availability_zones" {
  name  = "/environment/${var.environment_name}/terraform_variables/availability_zones"
  type  = "StringList"
  value = join(",", var.availability_zones)

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "models_client_caching_ttl_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/models_client_caching_ttl_in_seconds"
  type  = "String"
  value = var.models_client_caching_ttl_in_seconds

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "enable_lambda_insights" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/enable_lambda_insights"]
  value = var.enable_lambda_insights

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "config_caching_ttl_in_seconds" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/config_caching_ttl_in_seconds"]
  value = var.config_caching_ttl_in_seconds

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "gb_scanned_cutoff_per_query" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/gb_scanned_cutoff_per_query",
  ]

  value = var.gb_scanned_cutoff_per_query

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "enable_kinesis_shard_level_metrics_exports" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/enable_kinesis_shard_level_metrics",
    "/environment/${var.environment_name}/outputs/ENABLE_KINESIS_SHARD_LEVEL_METRICS",
  ]

  value = var.enable_kinesis_shard_level_metrics

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "use_athena_v3_exports" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/use_athena_v3",
    "/environment/${var.environment_name}/outputs/USE_ATHENA_V3",
  ]

  value = var.use_athena_v3

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "protect_telemetry_api_with_waf" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/protect_telemetry_api_with_waf",
    "/environment/${var.environment_name}/outputs/PROTECT_TELEMETRY_API_WITH_WAF",
  ]

  value = var.protect_telemetry_api_with_waf

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "protect_telemetry_api_with_waf_test" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/protect_telemetry_api_with_waf_test",
    "/environment/${var.environment_name}/outputs/PROTECT_TELEMETRY_API_WITH_WAF_TEST",
  ]

  value = var.protect_telemetry_api_with_waf_test

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "dbt_query_execution_monitoring_targets" {
  count = length(var.dbt_query_execution_monitoring_targets) > 0 ? 1 : 0
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/dbt_query_execution_monitoring_targets",
  ]

  value = join(",", var.dbt_query_execution_monitoring_targets)
  type  = "StringList"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "dbt_cron_schedule_expression" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/dbt_cron_schedule_expression",
  ]

  value = var.dbt_cron_schedule_expression

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "use_dynamic_configuration_for_telemetry_api" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/use_dynamic_configuration_for_telemetry_api",
  ]

  value = var.use_dynamic_configuration_for_telemetry_api

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "api_gateway_log_level" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/api_gateway_log_level",
  ]

  value = var.api_gateway_log_level

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "firehose_buffer_size_in_mb" {
  name  = "/environment/${var.environment_name}/terraform_variables/firehose_buffer_size_in_mb"
  type  = "String"
  value = var.firehose_buffer_size_in_mb

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "firehose_buffer_size_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/firehose_buffer_size_in_seconds"
  type  = "String"
  value = var.firehose_buffer_size_in_seconds

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "aggregated_record_max_size_in_bytes" {
  name  = "/environment/${var.environment_name}/terraform_variables/aggregated_record_max_size_in_bytes"
  type  = "String"
  value = var.aggregated_record_max_size_in_bytes

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "allow_event_id_override" {
  name  = "/environment/${var.environment_name}/terraform_variables/allow_event_id_override"
  type  = "String"
  value = var.allow_event_id_override

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "lock_telemetry_models" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/lock_telemetry_models"]
  value = var.lock_telemetry_models

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "model_validation_allow_extra_fields" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/model_validation_allow_extra_fields"]
  value = var.model_validation_allow_extra_fields

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "error_logging_mode" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/error_logging_mode"]
  value = var.error_logging_mode

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


resource "aws_ssm_parameter" "s3_backups_enabled" {
  name  = "/environment/${var.environment_name}/terraform_variables/s3_backups_enabled"
  type  = "String"
  value = var.s3_backups_enabled

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "validate_acm_certificate" {
  name  = "/environment/${var.environment_name}/terraform_variables/validate_acm_certificate"
  type  = "String"
  value = var.validate_acm_certificate

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_allowed_422_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_422_rate"
  type  = "String"
  value = var.events_api_allowed_422_rate

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_allowed_422_rate_min_sample_size" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_422_rate_min_sample_size"
  type  = "String"
  value = var.events_api_allowed_422_rate_min_sample_size

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "telemetry_api_5xx_rate_min_sample_size" {
  name  = "/environment/${var.environment_name}/terraform_variables/telemetry_api_5xx_rate_min_sample_size"
  type  = "String"
  value = var.telemetry_api_5xx_rate_min_sample_size

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_allowed_429_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_429_rate"
  type  = "String"
  value = var.events_api_allowed_429_rate

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_allowed_5xx_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_5xx_rate"
  type  = "String"
  value = var.events_api_allowed_5xx_rate

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_latency_threshold" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_latency_threshold"
  type  = "String"
  value = var.events_api_latency_threshold

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "events_api_latency_percentile" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_latency_percentile"
  type  = "String"
  value = var.events_api_latency_percentile

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "response_plan_type" {
  name  = "/environment/${var.environment_name}/terraform_variables/response_plan_type"
  type  = "String"
  value = var.response_plan_type

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "telemetry_api_latency_monitoring_period_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/telemetry_api_latency_monitoring_period_in_seconds"
  type  = "String"
  value = var.telemetry_api_latency_monitoring_period_in_seconds

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "run_dbt_tests" {
  source = "../modules/export"
  names  = [
    "/environment/${var.environment_name}/outputs/RUN_DBT_TESTS",
    "/environment/${var.environment_name}/terraform_variables/run_dbt_tests",
  ]
  value = var.run_dbt_tests

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "dbt_exports_enabled" {
  source = "../modules/export"
  names  = [
    "/environment/${var.environment_name}/outputs/DBT_EXPORTS_ENABLED",
    "/environment/${var.environment_name}/terraform_variables/dbt_exports_enabled",
  ]
  value = var.dbt_exports_enabled

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_ssm_parameter" "telemetry_contains_pii" {
  name  = "/environment/${var.environment_name}/terraform_variables/telemetry_contains_pii"
  type  = "String"
  value = var.telemetry_contains_pii

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "create_gcp_connection" {
  name  = "/environment/${var.environment_name}/terraform_variables/create_gcp_connection"
  type  = "String"
  value = var.create_gcp_connection

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "google_auds" {
  name  = "/environment/${var.environment_name}/terraform_variables/google_auds"
  type  = "StringList"
  value = join(",", var.google_auds)

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}