
# TODO events_api_allowed_422_rate should be 10% in dev, 0-1% in prod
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

  response_plan_arns = var.account_type == "prod" ? [local.prod_data_loss_response_plan_arn] : [local.dev_data_loss_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "telemetry_api_429_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_429_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_429_rate}%) 429 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 429
  allowed_rate = var.events_api_allowed_429_rate
  period = var.default_monitoring_period_in_seconds * 12

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  response_plan_arns = var.account_type == "prod" ? [local.prod_service_degradation_response_plan_arn] : [local.dev_service_degradation_response_plan_arn]

  tags = {
    tf_workspace = terraform.workspace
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

resource "aws_cloudwatch_composite_alarm" "telemetry_api_backend_429_rate" {
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_backend_429_rate"
  alarm_description = "Telemetry API backend (Lambda) was throttled"

  alarm_actions = var.account_type == "prod" ? [local.prod_service_degradation_response_plan_arn] : [local.dev_service_degradation_response_plan_arn]

  alarm_rule = trimspace(replace(local.telemetry_api_backend_429_rate_rule, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }
}

# we re-use events_api_allowed_429_rate since APIG returns 500 when lambda is throttled
module "telemetry_api_500_rate" {
  source = "../modules/api-gateway-status-code-rate-alarm"

  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_500_rate"
  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_429_rate}%) 500 error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"
  alarm_prefix = terraform.workspace

  http_status = 500
  allowed_rate = var.events_api_allowed_429_rate
  period = var.default_monitoring_period_in_seconds * 12

  total_metric_name = local.total_metric_name
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  tags = {
    tf_workspace = terraform.workspace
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

  # no dimension for this alarm, since it is based on a custom metric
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
    tf_workspace = terraform.workspace
  }
}








# In order to detect 5xx errors without catching Lambda throttles, we measure 5xx rate while we don't have any Lambda throttles
locals {
  telemetry_api_5xx_rate_no_lambda_throttle_rule = <<RULE
    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_5xx_rate.alarm_name}) AND
    NOT ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle_rate.alarm_name})
RULE
}

resource "aws_cloudwatch_composite_alarm" "telemetry_api_5xx_rate_no_lambda_throttle" {
  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx_rate_no_lambda_throttle"
  alarm_description = "Telemetry API return 5xx errors"

  alarm_actions = var.account_type == "prod" ? [local.prod_service_degradation_response_plan_arn] : [local.dev_service_degradation_response_plan_arn]

  alarm_rule = trimspace(replace(local.telemetry_api_5xx_rate_no_lambda_throttle_rule, "/\n+/", " "))

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_metric_alarm" "telemetry_api_5xx_rate" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx_rate"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned to many (>${var.events_api_allowed_5xx_rate}%) 5xx error codes (invalid data). See details about errors (with attached logs) in https://${var.environment_region}.console.aws.amazon.com/cloudwatch/home?region=${var.environment_region}#xray:traces/query"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = 1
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





# TODO add latency alarm





#locals {
#  alarm_rule_with_newlines = <<-EOF
#    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_5xx.alarm_name}) OR
#    ALARM(${aws_cloudwatch_metric_alarm.telemetry_api_lambda_throttle.alarm_name})
#  EOF
#}

#resource "aws_cloudwatch_composite_alarm" "telemetry_api_error" {
#  alarm_name        = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_error"
#  alarm_description = "API returned a server error, and/or API lambda was throttled"
#
#  insufficient_data_actions = []
#  alarm_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]
#  ok_actions = [data.terraform_remote_state.game_account.outputs.sns_topic_telemetry_api_alarms_arn]
#
#  alarm_rule = trimspace(replace(local.alarm_rule_with_newlines, "/\n+/", " "))
#
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}

## TODO monitor 500 but do not raise alarm when 500 are due to lambda throttling
## TODO test triggering an error in Lambda and see what error code we get back from APIG
#resource "aws_cloudwatch_metric_alarm" "telemetry_api_5xx" {
#  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_5xx"
#  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API returned 5xx error codes (server error)"
#
#  namespace           = "AWS/ApiGateway"
#  metric_name         = "5XXError"
#  dimensions = {
#    ApiName = aws_api_gateway_rest_api.telemetry.name
#  }
#
#  comparison_operator = "GreaterThanThreshold"
#  evaluation_periods  = 1
#  period              = var.default_monitoring_period_in_seconds
#  statistic           = "Sum"
#  threshold           = 0
#  treat_missing_data  = "notBreaching"
#
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}

#resource "aws_cloudwatch_metric_alarm" "telemetry_api_lambda_throttle" {
#  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_api_lambda_throttle"
#  alarm_description         = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry API lambda was throttled"
#
#  namespace                 = "AWS/Lambda"
#  metric_name               = "Throttles"
#  dimensions = {
#    FunctionName = aws_lambda_function.telemetry.function_name
#  }
#
#  comparison_operator       = "GreaterThanThreshold"
#  evaluation_periods        = 1
#  period                    = var.default_monitoring_period_in_seconds
#  statistic                 = "Sum"
#  threshold                 = 0
#  treat_missing_data        = "notBreaching"
#
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}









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

  # TODO
  alarm_actions = [(var.account_type == "prod" ? local.prod_data_loss_response_plan_arn : local.dev_data_loss_response_plan_arn)]

  tags = {
    tf_workspace = terraform.workspace
  }
}
