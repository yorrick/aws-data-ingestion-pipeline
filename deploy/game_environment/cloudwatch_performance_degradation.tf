
# http 429 status code monitoring for API Gateway throttling
module "telemetry_api_429_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_429_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned too many (>${var.events_api_allowed_429_rate}%) 429 error codes (too many requests). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 429
  allowed_rate = var.events_api_allowed_429_rate
  period = var.default_monitoring_period_in_seconds * 12

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  response_plan_arns = contains(keys(local.response_plans["service_degradation_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["service_degradation_response_plan_arn"][var.response_plan_type]] : []

  tags = {

    application = "hydra-telemetry-aws-ingest"
  }
}


locals {
  telemetry_api_429_period = var.default_monitoring_period_in_seconds * 12
  telemetry_api_429_namespace = "HydraSkynet/TelemetryIngest"
  telemetry_api_429_dimensions = {
    FunctionName = aws_lambda_function.telemetry.function_name
  }
}


resource "aws_cloudwatch_metric_alarm" "telemetry_api_events_429_rate" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_events_429_rate"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  threshold                 = var.events_api_allowed_429_rate
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["service_degradation_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["service_degradation_response_plan_arn"][var.response_plan_type]] : []

  metric_query {
    id          = "errors_429_rate"
    expression  = "(errors_429_count / count) * 100"
    label       = "429 rate"
    return_data = "true"
  }

  metric_query {
    id = "errors_429_count"

    metric {
      namespace   = local.telemetry_api_429_namespace
      metric_name = "429"
      dimensions = local.telemetry_api_429_dimensions
      period      = local.telemetry_api_429_period
      stat        = "Sum"
    }
  }

  metric_query {
    id = "count"

    metric {
      namespace   = local.telemetry_api_429_namespace
      metric_name = "total"
      dimensions = local.telemetry_api_429_dimensions
      period      = local.telemetry_api_429_period
      stat        = "Sum"
    }
  }

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type = "telemetry_api_events_429_rate"
  }
}




# When lambda is throttled, APIG returns 500, not 429
# We detect backend throttling by checking for 500 at API level combined with 429 at lambda level
# TODO do we really need to combine these two alarms? Would monitoring lambda throttle rate be enough?
locals {
  telemetry_api_backend_429_rate_rule = <<RULE
    ALARM(${module.telemetry_api_500_rate.alarm_name}) AND
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle_rate.alarm_name})
RULE
}

# Lambda throttling monitoring
resource "aws_cloudwatch_composite_alarm" "telemetry_api_backend_429_rate" {
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_backend_429_rate"
  alarm_description = "Telemetry API backend (Lambda) was throttled"

  alarm_actions = contains(keys(local.response_plans["service_degradation_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["service_degradation_response_plan_arn"][var.response_plan_type]] : []

  alarm_rule = trimspace(replace(local.telemetry_api_backend_429_rate_rule, "/\n+/", " "))

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type  = "telemetry_api_backend_429_rate"
  }

  depends_on = [
    module.telemetry_api_500_rate,
    aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle_rate
  ]
}

# we re-use events_api_allowed_429_rate since APIG returns 500 when lambda is throttled
module "telemetry_api_500_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_500_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned too many (>${var.events_api_allowed_429_rate}%) 500 error codes (internal error). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 500
  allowed_rate = var.events_api_allowed_429_rate
  period = var.default_monitoring_period_in_seconds * 12

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_lambda_throttle_rate" {
  alarm_name                = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_lambda_throttle_rate"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API lambda was throttled"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  threshold                 = var.events_api_allowed_429_rate
  treat_missing_data        = "notBreaching"

  metric_query {
    id          = "lambda_throttle_rate"
    # invocations do not count throttles
    expression  = "(total_throttle / (invocations + total_throttle)) * 100"
    label       = "Lambda throttle rate"
    return_data = "true"
  }

  metric_query {
    id = "total_throttle"

    metric {
      namespace   = "AWS/Lambda"
      metric_name = "Throttles"
      dimensions  = {
        FunctionName = aws_lambda_function.telemetry.function_name
      }
      period      = var.default_monitoring_period_in_seconds
      stat        = "Sum"
    }
  }

  # invocations do not count throttles
  metric_query {
    id = "invocations"

    metric {
      namespace   = "AWS/Lambda"
      metric_name = "Invocations"
      dimensions  = {
        FunctionName = aws_lambda_function.telemetry.function_name
      }
      period      = var.default_monitoring_period_in_seconds
      stat        = "Sum"
    }
  }

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type = "telemetry_api_lambda_throttle_rate"
  }
}



resource "aws_cloudwatch_metric_alarm" "telemetry_api_latency" {
  alarm_name                = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_latency"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API latency is too high"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 4
  # TODO use datapoints_to_alarm?
  threshold                 = var.events_api_latency_threshold
  treat_missing_data        = "notBreaching"

  namespace   = "AWS/ApiGateway"
  metric_name = "Latency"
  dimensions = {
    ApiName = aws_api_gateway_rest_api.telemetry.name
  }

  period                    = var.telemetry_api_latency_monitoring_period_in_seconds
  extended_statistic        = var.events_api_latency_percentile
  evaluate_low_sample_count_percentiles = "ignore"

  alarm_actions = contains(keys(local.response_plans["service_degradation_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["service_degradation_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type = "telemetry_api_latency"
  }
}
