# All parameters under "/environment/${var.environment_name}/terraform_variables/" are given to terraform
# as variables during apply

resource "aws_ssm_parameter" "environment_name" {
  name  = "/environment/${var.environment_name}/environment_name"
  type  = "String"
  value = var.environment_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "dbt_whitelabel" {
  name  = "/environment/${var.environment_name}/terraform_variables/dbt_whitelabel"
  type  = "String"
  value = var.dbt_whitelabel

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "product_name" {
  name  = "/environment/${var.environment_name}/terraform_variables/product_name"
  type  = "String"
  value = var.product_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "account_type" {
  name  = "/environment/${var.environment_name}/terraform_variables/account_type"
  type  = "String"
  value = var.account_type

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_redshift_resources" {
  name  = "/environment/${var.environment_name}/terraform_variables/create_redshift_resources"
  type  = "String"
  value = var.create_redshift_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "force_data_studio_user_recreation_value" {
  name  = "/environment/${var.environment_name}/terraform_variables/force_data_studio_user_recreation_value"
  type  = "String"
  value = local.force_data_studio_user_recreation_value

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_airflow_resources" {
  name  = "/environment/${var.environment_name}/terraform_variables/create_airflow_resources"
  type  = "String"
  value = var.create_airflow_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_ecs_resources" {
  name  = "/environment/${var.environment_name}/terraform_variables/create_ecs_resources"
  type  = "String"
  value = var.create_ecs_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_canaries" {
  name  = "/environment/${var.environment_name}/terraform_variables/create_canaries"
  type  = "String"
  value = var.create_canaries

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "allow_analytics_qs_access" {
  name  = "/environment/${var.environment_name}/terraform_variables/allow_analytics_qs_access"
  type  = "String"
  value = var.allow_analytics_qs_access

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "log_level" {
  name  = "/environment/${var.environment_name}/terraform_variables/log_level"
  type  = "String"
  value = var.log_level

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "extra_whitelisted_ips" {
  count = length(var.extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/environment/${var.environment_name}/terraform_variables/extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.extra_whitelisted_ips)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "lambda_reserved_concurrent_executions" {
  name  = "/environment/${var.environment_name}/terraform_variables/lambda_reserved_concurrent_executions"
  type  = "String"
  value = var.lambda_reserved_concurrent_executions

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "availability_zones" {
  name  = "/environment/${var.environment_name}/terraform_variables/availability_zones"
  type  = "StringList"
  value = join(",", var.availability_zones)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "models_client_caching_ttl_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/models_client_caching_ttl_in_seconds"
  type  = "String"
  value = var.models_client_caching_ttl_in_seconds

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "enable_lambda_insights" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/enable_lambda_insights"]
  value = var.enable_lambda_insights

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "config_caching_ttl_in_seconds" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/config_caching_ttl_in_seconds"]
  value = var.config_caching_ttl_in_seconds

  tags = {
    tf_workspace = terraform.workspace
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
    tf_workspace = terraform.workspace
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
    tf_workspace = terraform.workspace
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
    tf_workspace = terraform.workspace
  }
}

module "dbt_query_execution_time_to_monitor" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/dbt_query_execution_time_to_monitor",
  ]

  value = join(",", var.dbt_query_execution_time_to_monitor)
  type  = "StringList"

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "use_dynamic_configuration_for_telemetry_api" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/terraform_variables/use_dynamic_configuration_for_telemetry_api",
  ]

  value = var.use_dynamic_configuration_for_telemetry_api

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "firehose_buffer_size_in_mb" {
  name  = "/environment/${var.environment_name}/terraform_variables/firehose_buffer_size_in_mb"
  type  = "String"
  value = var.firehose_buffer_size_in_mb

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "firehose_buffer_size_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/firehose_buffer_size_in_seconds"
  type  = "String"
  value = var.firehose_buffer_size_in_seconds

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "aggregated_record_max_size_in_bytes" {
  name  = "/environment/${var.environment_name}/terraform_variables/aggregated_record_max_size_in_bytes"
  type  = "String"
  value = var.aggregated_record_max_size_in_bytes

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "allow_event_id_override" {
  name  = "/environment/${var.environment_name}/terraform_variables/allow_event_id_override"
  type  = "String"
  value = var.allow_event_id_override

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "lock_telemetry_models" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/terraform_variables/lock_telemetry_models"]
  value = var.lock_telemetry_models

  tags = {
    tf_workspace = terraform.workspace
  }
}


resource "aws_ssm_parameter" "airflow_log_level" {
  name  = "/environment/${var.environment_name}/terraform_variables/airflow_log_level"
  type  = "String"
  value = var.airflow_log_level

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "s3_backups_enabled" {
  name  = "/environment/${var.environment_name}/terraform_variables/s3_backups_enabled"
  type  = "String"
  value = var.s3_backups_enabled

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "validate_acm_certificate" {
  name  = "/environment/${var.environment_name}/terraform_variables/validate_acm_certificate"
  type  = "String"
  value = var.validate_acm_certificate

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_allowed_422_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_422_rate"
  type  = "String"
  value = var.events_api_allowed_422_rate

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_allowed_422_rate_min_sample_size" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_422_rate_min_sample_size"
  type  = "String"
  value = var.events_api_allowed_422_rate_min_sample_size

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "telemetry_api_5xx_rate_min_sample_size" {
  name  = "/environment/${var.environment_name}/terraform_variables/telemetry_api_5xx_rate_min_sample_size"
  type  = "String"
  value = var.telemetry_api_5xx_rate_min_sample_size

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_allowed_429_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_429_rate"
  type  = "String"
  value = var.events_api_allowed_429_rate

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_allowed_5xx_rate" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_allowed_5xx_rate"
  type  = "String"
  value = var.events_api_allowed_5xx_rate

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_latency_threshold" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_latency_threshold"
  type  = "String"
  value = var.events_api_latency_threshold

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "events_api_latency_percentile" {
  name  = "/environment/${var.environment_name}/terraform_variables/events_api_latency_percentile"
  type  = "String"
  value = var.events_api_latency_percentile

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "response_plan_type" {
  name  = "/environment/${var.environment_name}/terraform_variables/response_plan_type"
  type  = "String"
  value = var.response_plan_type

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "telemetry_api_latency_monitoring_period_in_seconds" {
  name  = "/environment/${var.environment_name}/terraform_variables/telemetry_api_latency_monitoring_period_in_seconds"
  type  = "String"
  value = var.telemetry_api_latency_monitoring_period_in_seconds

  tags = {
    tf_workspace = terraform.workspace
  }
}
