resource "aws_cloudwatch_metric_alarm" "telemetry_api_422" {
  # no dimension for this alarm, since it is based on a custom metric
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  metric_name               = aws_cloudwatch_log_metric_filter.telemetry_api_access_logs_422.metric_transformation[0].name
  namespace                 = "LogMetrics"
  period                    = 300
  statistic                 = "Sum"
  threshold                 = "0"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 422 error codes (invalid data)"
  treat_missing_data        = "notBreaching"
  # TODO add topic arn
  insufficient_data_actions = []
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_429" {
  # no dimension for this alarm, since it is based on a custom metric
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_429"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  metric_name               = aws_cloudwatch_log_metric_filter.telemetry_api_access_logs_429.metric_transformation[0].name
  namespace                 = "LogMetrics"
  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = "0"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 429 error codes (too many requests)"
  treat_missing_data        = "notBreaching"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_lambda_throttle" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_lambda_throttle"

  dimensions = {
    FunctionName = aws_lambda_function.telemetry.function_name
  }

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  metric_name               = "Throttles"
  namespace                 = "AWS/Lambda"
  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = "0"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API lambda was throttled"
  treat_missing_data        = "notBreaching"

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  alarm_rule_with_newlines = <<-EOF
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_429.alarm_name}) OR
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle.alarm_name})
  EOF
}

resource "aws_cloudwatch_composite_alarm" "telemetry_api_too_many_requests" {
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_too_many_requests"
  alarm_description = "API returned a 429 code, and/or API lambda was throttled"

  insufficient_data_actions = []
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

  alarm_rule = trimspace(replace(local.alarm_rule_with_newlines, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_5xx" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx"

  dimensions = {
    ApiName = aws_api_gateway_rest_api.telemetry.name
  }

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "5XXError"
  namespace           = "AWS/ApiGateway"
  period              = var.default_monitoring_period_in_seconds
  statistic           = "Sum"
  threshold           = "2"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 5xx error codes (server error)"
  treat_missing_data  = "notBreaching"

  insufficient_data_actions = []
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_sns_topic" "telemetry_api_alarms" {
  name         = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_alarms"
  display_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_alarms"
}

resource "aws_sns_topic_policy" "telemetry_api_alarms" {
  arn = aws_sns_topic.telemetry_api_alarms.arn

  policy = data.aws_iam_policy_document.telemetry_api_alarms.json
}

data "aws_iam_policy_document" "telemetry_api_alarms" {
  policy_id = "telemetry_api_alarms_Allow_Publish_Alarms"

  statement {
    actions = [
      "sns:Publish"
    ]
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    resources = [
      aws_sns_topic.telemetry_api_alarms.arn,
    ]

    sid = "telemetry_api_alarms_Allow_Publish_Alarms"
  }
}

# TODO test AWS ChatOps to forward alarms to slack
