
module "telemetry_api_422_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_422_rate}%) 422 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 422
  allowed_rate = var.events_api_allowed_422_rate
  period = var.default_monitoring_period_in_seconds * 12
  min_sample_size = var.events_api_allowed_422_rate_min_sample_size

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  response_plan_arns = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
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

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]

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
  alarm_name = "${local.alarm_name_5xx}_internal"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_5xx_rate}%) 5xx error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 12
  threshold                 = var.events_api_allowed_5xx_rate
  treat_missing_data        = "notBreaching"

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
      dimensions = {
        ApiName = aws_api_gateway_rest_api.telemetry.name
      }
      period      = var.default_monitoring_period_in_seconds
      stat        = "Sum"
    }
  }

  metric_query {
    id = "count"

    metric {
      namespace   = "AWS/ApiGateway"
      metric_name = "Count"
      dimensions = {
        ApiName = aws_api_gateway_rest_api.telemetry.name
      }
      period      = var.default_monitoring_period_in_seconds
      stat        = "Sum"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "too_few_data_points" {
  alarm_name = "${local.alarm_name_5xx}-too_few_data_points"

  comparison_operator       = "LessThanThreshold"
  evaluation_periods        = 1
  threshold                 = var.telemetry_api_5xx_rate_min_sample_size
  treat_missing_data        = "notBreaching"

  namespace   = "AWS/ApiGateway"
  metric_name = "Count"
  dimensions = {
    ApiName = aws_api_gateway_rest_api.telemetry.name
  }
  period      = var.default_monitoring_period_in_seconds
  statistic   = "Sum"
}


resource "aws_cloudwatch_metric_alarm" "kinesis_iterator_age" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-kinesis_iterator_age"
  alarm_description   = "Kinesis is going to drop messages as soon as iterator age reaches retention period"

  comparison_operator       = "GreaterThanOrEqualToThreshold"
  evaluation_periods        = 1
  period                    = var.default_monitoring_period_in_seconds
  threshold                 = (aws_kinesis_stream.telemetry.retention_period * 60 * 60 * 1000) * 0.9
  treat_missing_data        = "notBreaching"
  statistic                 = "Maximum"

  namespace   = "AWS/Kinesis"
  metric_name = "GetRecords.IteratorAgeMilliseconds"
  dimensions = {
    StreamName = aws_kinesis_stream.telemetry.name
  }

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]
}

# This metric covers all canaries created in the env:
resource "aws_cloudwatch_metric_alarm" "canary_fail" {

  count = var.create_canaries ? 1 : 0

  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-canary-fail"
  alarm_description   = "A canary is reporting as failed"

  comparison_operator       = "LessThanThreshold"
  evaluation_periods        = 1
  period                    = var.default_monitoring_period_in_seconds
  threshold                 = 100
  treat_missing_data        = "notBreaching"
  statistic                 = "Average"

  namespace   = "CloudWatchSynthetics"
  metric_name = "SuccessPercent"

  alarm_actions = var.response_plan_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]
}
