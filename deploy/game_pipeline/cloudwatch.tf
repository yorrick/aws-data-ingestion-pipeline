resource "aws_cloudwatch_metric_alarm" "telemetry_api_422" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_422"
  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 422 error codes (invalid data)"

  # no dimension for this alarm, since it is based on a custom metric
  namespace                 = "LogMetrics"
  metric_name               = aws_cloudwatch_log_metric_filter.telemetry_api_access_logs_422.metric_transformation[0].name

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  treat_missing_data        = "notBreaching"

  insufficient_data_actions = []
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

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
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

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
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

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

  insufficient_data_actions = []
  alarm_actions = [aws_sns_topic.telemetry_api_alarms.arn]
  ok_actions = [aws_sns_topic.telemetry_api_alarms.arn]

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
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry Firehose had issues delivering data to S3"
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
