
resource "aws_cloudwatch_metric_alarm" "glue_partition_manager_dlq" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-glue_partition_manager_dlq"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Glue partition manager SQS DLQ contains messages, please fix the issue, then replay messages with \"Redrive to source queue(s)\" option in web UI"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = aws_sqs_queue.glue_partition_manager_dlq.name
  }

  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_cloudwatch_metric_alarm" "data_notifications_failed" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-data_notifications_failed"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace           = "AWS/SNS"
  metric_name         = "NumberOfNotificationsFailed"

  dimensions = {
    TopicName = module.data_sns_notifications.sns_topic_name
  }

  period              = var.default_monitoring_period_in_seconds
  statistic           = "Sum"
  threshold           = 0

  alarm_description = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} SNS topic could not deliver data to subscribers"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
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

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_cloudwatch_metric_alarm" "athena_data_error" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-athena_data_error"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Athena was not able to parse the data on S3 given the schema. Please check the data and the schema"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"

  namespace   = "HydraSkynet/TelemetryIngest"
  metric_name = "AthenaDataError"

  dimensions = {
    Environment = aws_athena_workgroup.telemetry.name
  }

  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Sum"
  threshold                 = 0
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}
