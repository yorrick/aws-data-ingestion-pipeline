
module "telemetry_api_422_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_422_rate}%) 422 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 422
  allowed_rate = var.events_api_allowed_422_rate
  period = var.default_monitoring_period_in_seconds * 12

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  response_plan_arn = var.account_type == "prod" ? local.prod_data_loss_response_plan_arn : local.dev_data_loss_response_plan_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_422_rate" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422_rate"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_422_rate}%) 422 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  threshold                 = var.events_api_allowed_422_rate
  treat_missing_data        = "notBreaching"

  metric_query {
    id          = "telemetry_api_422_rate"
    expression  = "(total_422 / total) * 100"
    label       = "422 Rate"
    return_data = "true"
  }

  # no dimension for this alarm, since it is based on a custom metric
  metric_query {
    id = "total_422"

    metric {
      metric_name = "${terraform.workspace}-telemetry_api_access_logs_422"
      namespace   = "LogMetrics"
      period      = var.default_monitoring_period_in_seconds * 12
      stat        = "Sum"
    }
  }

  # no dimension for this alarm, since it is based on a custom metric
  metric_query {
    id = "total"

    metric {
      metric_name = "${terraform.workspace}-telemetry_api_access_logs_all"
      namespace   = "LogMetrics"
      period      = var.default_monitoring_period_in_seconds * 12
      stat        = "Sum"
    }
  }

  alarm_actions = var.account_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_429" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_429"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 429 error codes (too many requests)"

  # no dimension for this alarm, since it is based on a custom metric
  namespace                 = "LogMetrics"
  metric_name               = aws_cloudwatch_log_metric_filter.telemetry_api_access_logs_429.metric_transformation[0].name

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  treat_missing_data        = "notBreaching"

  insufficient_data_actions = []
  # TODO 429 is not necessarily data loss since retries will be attempted
#  alarm_actions = [local.data_loss_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}


locals {
  alarm_rule_with_newlines = <<-EOF
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_5xx.alarm_name}) OR
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle.alarm_name})
  EOF
}

resource "aws_cloudwatch_composite_alarm" "telemetry_api_error" {
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_error"
  alarm_description = "API returned a server error, and/or API lambda was throttled"

  insufficient_data_actions = []
  alarm_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]
  ok_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]

  alarm_rule = trimspace(replace(local.alarm_rule_with_newlines, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_5xx" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 5xx error codes (server error)"

  namespace           = "AWS/ApiGateway"
  metric_name         = "5XXError"
  dimensions = {
    ApiName = aws_api_gateway_rest_api.telemetry.name
  }

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  period              = var.default_monitoring_period_in_seconds
  statistic           = "Sum"
  threshold           = 0
  treat_missing_data  = "notBreaching"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_lambda_throttle" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_lambda_throttle"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API lambda was throttled"

  namespace                 = "AWS/Lambda"
  metric_name               = "Throttles"
  dimensions = {
    FunctionName = aws_lambda_function.telemetry.function_name
  }

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  treat_missing_data        = "notBreaching"

  tags = {
    tf_workspace = terraform.workspace
  }
}









resource "aws_cloudwatch_metric_alarm" "glue_partition_manager_dlq" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-glue_partition_manager_dlq"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Glue partition manager SQS DLQ contains messages, please fix the issue, then replay messages with \"Redrive to source queue(s)\" option in web UI"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"

  metric_name = "ApproximateNumberOfMessagesVisible"
  namespace   = "AWS/SQS"

  dimensions = {
    QueueName = aws_sqs_queue.glue_partition_manager_dlq.name
  }

  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"
  alarm_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]
  ok_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}













# We monitor Firehose delivery through logs presence in Firehose's Destination error logs
resource "aws_cloudwatch_metric_alarm" "telemetry_firehose_destination_error_logs" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_firehose_destination_error_logs"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace           = "AWS/Logs"
  metric_name         = "IncomingLogEvents"
  dimensions = {
    LogGroupName = aws_cloudwatch_log_group.telemetry.name
  }

  period              = var.default_monitoring_period_in_seconds
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry Firehose had issues delivering data to S3. Data that could not be saved will be stored in S3 error prefix in the same bucket"
  treat_missing_data  = "notBreaching"

  insufficient_data_actions = []
  alarm_actions = [(var.account_type == "prod" ? local.prod_data_loss_response_plan_arn : local.dev_data_loss_response_plan_arn)]

  tags = {
    tf_workspace = terraform.workspace
  }
}
