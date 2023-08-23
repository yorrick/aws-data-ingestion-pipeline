# TODO should this be moved to account level since there's only one ACL per account?
resource "aws_cloudwatch_metric_alarm" "waf_blocked_requests" {
  count             = var.protect_telemetry_api_with_waf ? 1 : 0
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_waf_blocked_requests"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace}  WAF blocked some requests. See details in Athena in Operation account where all WAF logs are consolidated"

  comparison_operator = "GreaterThanUpperThreshold"
  evaluation_periods  = 1
#  metric_name         = "BlockedRequests"
#  namespace           = "AWS/WAFV2"
#  period              = 60
  datapoints_to_alarm = 1

  threshold_metric_id = "anomaly_detection_band"

  metric_query {
    id          = "blocked_requests"
    return_data = true

    metric {
      dimensions = {
        Region = var.environment_region
        Rule   = "ALL"
        WebACL = data.external.telemetry_api_acl_name.result.Name
      }
      metric_name = "BlockedRequests"
      namespace   = "AWS/WAFV2"
      period      = 3600
      stat        = "Sum"
    }
  }
  metric_query {
    expression  = "ANOMALY_DETECTION_BAND(blocked_requests, 6)"
    id          = "anomaly_detection_band"
    label       = "BlockedRequests (expected)"
    return_data = true
  }

  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : []

#  dimensions = {
#    Region = var.environment_region
#    Rule   = "ALL"
#    WebACL = data.external.telemetry_api_acl_name.result.Name
#  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

# the aws_wafv2_web_acl data source does not support searching by name prefix so we use an external data source
data "external" "telemetry_api_acl_name" {
  program = [
    "sh", "-c",
    "aws wafv2 list-web-acls --scope REGIONAL --query 'WebACLs[?starts_with(Name, `FMManagedWebACLV2-telemetry_api-`) == `true`] | [0]'"
  ]
}

locals {
  telemetry_api_422_evaluation_periods = 1
  telemetry_api_422_period             = var.default_monitoring_period_in_seconds * 12
  telemetry_api_422_namespace          = "HydraSkynet/TelemetryIngest"
  telemetry_api_422_dimensions         = {
    FunctionName = aws_lambda_function.telemetry.function_name
  }

  alarm_name_422 = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422_rate"

  telemetry_api_422_rate_rule = <<RULE
    ALARM(${var.response_plan_type == "prod" ? aws_cloudwatch_metric_alarm.telemetry_api_422_rate_internal[0].alarm_name : aws_cloudwatch_metric_alarm.telemetry_api_422_anomaly[0].alarm_name}) AND
    NOT ALARM(${aws_cloudwatch_metric_alarm.too_few_data_points_422.alarm_name})
  RULE
}

resource "aws_cloudwatch_composite_alarm" "telemetry_api_422_rate" {
  alarm_name        = local.alarm_name_422
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_422_rate}%) 422 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [
    local.dev_data_loss_response_plan_arn
  ]

  alarm_rule = trimspace(replace(local.telemetry_api_422_rate_rule, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_metric_alarm.telemetry_api_422_rate_internal,
    aws_cloudwatch_metric_alarm.telemetry_api_422_anomaly,
    aws_cloudwatch_metric_alarm.too_few_data_points_422,
  ]
}


resource "aws_cloudwatch_metric_alarm" "telemetry_api_422_rate_internal" {
  count = var.response_plan_type == "prod" ? 1 : 0
  alarm_name = "${local.alarm_name_422}_internal"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = local.telemetry_api_422_evaluation_periods
  threshold           = var.events_api_allowed_422_rate
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "errors_422_rate"
    expression  = "(errors_422_count / count) * 100"
    label       = "422 rate"
    return_data = "true"
  }

  metric_query {
    id = "errors_422_count"

    metric {
      namespace   = local.telemetry_api_422_namespace
      metric_name = "422"
      dimensions  = local.telemetry_api_422_dimensions
      # defaults to 1h
      period      = local.telemetry_api_422_period
      stat        = "Sum"
    }
  }

  metric_query {
    id = "count"

    metric {
      namespace   = local.telemetry_api_422_namespace
      metric_name = "total"
      dimensions  = local.telemetry_api_422_dimensions
      # defaults to 1h
      period      = local.telemetry_api_422_period
      stat        = "Sum"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_422_anomaly" {
  count = var.response_plan_type == "prod" ? 0 : 1
  alarm_name = "${local.alarm_name_422}_anomaly"

  comparison_operator = "GreaterThanUpperThreshold"
  evaluation_periods  = 3
  datapoints_to_alarm = 2

  threshold_metric_id = "anomaly_detection_band"

  metric_query {
    expression  = "ANOMALY_DETECTION_BAND(errors_422_rate, 30)"
    id          = "anomaly_detection_band"
    label       = "422 rate (expected)"
    return_data = true
  }

  metric_query {
    id          = "errors_422_rate"
    expression  = "(errors_422_count / count) * 100"
    label       = "422 rate"
    return_data = "true"
  }

  metric_query {
    id = "errors_422_count"

    metric {
      namespace   = local.telemetry_api_422_namespace
      metric_name = "422"
      dimensions  = local.telemetry_api_422_dimensions
      # defaults to 1h
      period      = local.telemetry_api_422_period
      stat        = "Sum"
    }
  }

  metric_query {
    id = "count"

    metric {
      namespace   = local.telemetry_api_422_namespace
      metric_name = "total"
      dimensions  = local.telemetry_api_422_dimensions
      # defaults to 1h
      period      = local.telemetry_api_422_period
      stat        = "Sum"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "too_few_data_points_422" {
  alarm_name = "${local.alarm_name_422}-too_few_data_points"

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = local.telemetry_api_422_evaluation_periods
  threshold           = var.events_api_allowed_422_rate_min_sample_size
  treat_missing_data  = "notBreaching"

  namespace   = local.telemetry_api_422_namespace
  metric_name = "total"
  dimensions  = local.telemetry_api_422_dimensions
  period      = local.telemetry_api_422_period
  statistic   = "Sum"
}


# In order to detect 5xx errors without catching Lambda throttles, we measure 5xx rate while we don't have any Lambda throttles
locals {
  telemetry_api_5xx_rate_rule = <<RULE
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_5xx_rate_internal.alarm_name}) AND
    NOT ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle_rate.alarm_name}) AND
    NOT ALARM(${aws_cloudwatch_metric_alarm.too_few_data_points.alarm_name})
RULE

  alarm_name_5xx = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx_rate"
}

resource "aws_cloudwatch_composite_alarm" "telemetry_api_5xx_rate" {
  alarm_name        = local.alarm_name_5xx
  alarm_description = "Telemetry API return 5xx errors"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [
    local.dev_data_loss_response_plan_arn
  ]

  alarm_rule = trimspace(replace(local.telemetry_api_5xx_rate_rule, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_metric_alarm.telemetry_api_5xx_rate_internal,
    aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle_rate,
    aws_cloudwatch_metric_alarm.too_few_data_points,
  ]
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_5xx_rate_internal" {
  alarm_name        = "${local.alarm_name_5xx}_internal"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_5xx_rate}%) 5xx error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 12
  threshold           = var.events_api_allowed_5xx_rate
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "errors_5xx_rate"
    expression  = "(errors_5xx_count / count) * 100"
    label       = "5xx rate"
    return_data = "true"
  }

  metric_query {
    id = "errors_5xx_count"

    metric {
      namespace   = "AWS/ApiGateway"
      metric_name = "5XXError"
      dimensions  = {
        ApiName = aws_api_gateway_rest_api.telemetry.name
      }
      period = var.default_monitoring_period_in_seconds
      stat   = "Sum"
    }
  }

  metric_query {
    id = "count"

    metric {
      namespace   = "AWS/ApiGateway"
      metric_name = "Count"
      dimensions  = {
        ApiName = aws_api_gateway_rest_api.telemetry.name
      }
      period = var.default_monitoring_period_in_seconds
      stat   = "Sum"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "too_few_data_points" {
  alarm_name = "${local.alarm_name_5xx}-too_few_data_points"

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  threshold           = var.telemetry_api_5xx_rate_min_sample_size
  treat_missing_data  = "notBreaching"

  namespace   = "AWS/ApiGateway"
  metric_name = "Count"
  dimensions  = {
    ApiName = aws_api_gateway_rest_api.telemetry.name
  }
  period    = var.default_monitoring_period_in_seconds
  statistic = "Sum"
}


# This metric covers all canaries created in the env:
resource "aws_cloudwatch_metric_alarm" "canary_fail" {

  count = var.create_canaries ? 1 : 0

  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-canary-fail"
  alarm_description = "A canary is reporting as failed"

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  period              = var.default_monitoring_period_in_seconds
  threshold           = 100
  treat_missing_data  = "notBreaching"
  statistic           = "Average"

  namespace   = "CloudWatchSynthetics"
  metric_name = "SuccessPercent"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [
    local.dev_data_loss_response_plan_arn
  ]
}
