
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
