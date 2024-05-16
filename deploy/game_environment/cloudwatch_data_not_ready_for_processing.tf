
resource "aws_cloudwatch_metric_alarm" "glue_partition_manager_falling_behind" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-glue_partition_manager_falling_behind"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Glue partition manager is falling behind"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"

  namespace   = "AWS/SQS"
  metric_name = "ApproximateAgeOfOldestMessage"

  dimensions = {
    QueueName = aws_sqs_queue.glue_partition_manager.name
  }

  period                    = var.default_monitoring_period_in_seconds
  statistic                 = "Maximum"
  # 600s => 10 minutes
  threshold                 = 600
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type  = "glue_partition_manager_falling_behind"
  }
}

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
    alarm_type  = "glue_partition_manager_dlq"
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
    alarm_type  = "data_notifications_failed"
  }
}


## We monitor Firehose delivery through logs presence in Firehose's Destination error logs
#resource "aws_cloudwatch_metric_alarm" "telemetry_firehose_destination_error_logs" {
#  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_firehose_destination_error_logs"
#
#  comparison_operator = "GreaterThanThreshold"
#  evaluation_periods  = 1
#
#  namespace           = "AWS/Logs"
#  metric_name         = "IncomingLogEvents"
#  dimensions = {
#    LogGroupName = aws_cloudwatch_log_group.telemetry.name
#  }
#
#  period              = var.default_monitoring_period_in_seconds
#  statistic           = "Sum"
#  threshold           = 0
#  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry Firehose had issues delivering data to S3. Data that could not be saved will be stored in S3 error prefix in the same bucket"
#  treat_missing_data  = "notBreaching"
#
#  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []
#
#  tags = {
#    application = "hydra-telemetry-aws-ingest"
#  }
#}

# monitor Firehose delivery through S3 PutRequests metric should be enough to cover all cases
resource "aws_cloudwatch_metric_alarm" "firehose_error_files" {
  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-firehose_error_files"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace           = "AWS/S3"
  metric_name         = "PutRequests"
  dimensions = {
    BucketName = aws_s3_bucket.telemetry.bucket
    FilterId  = aws_s3_bucket_metric.firehose_errors.name
  }

  period              = var.default_monitoring_period_in_seconds
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry Firehose had issues delivering data to S3. Data that could not be saved will be stored in S3 error prefix in s3://${aws_s3_bucket.telemetry.bucket}/${var.error_output_prefix}/"
  treat_missing_data  = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
    alarm_type  = "firehose_error_files"
  }
}


# PartitionCountExceeded errors do not affect DeliveryToS3.Success metric, so we need to monitor them separately
#resource "aws_cloudwatch_metric_alarm" "telemetry_firehose_partition_count_exceeded" {
#  alarm_name = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-telemetry_firehose_partition_count_exceeded"
#
#  comparison_operator = "GreaterThanThreshold"
#  evaluation_periods  = 1
#
#  namespace           = "AWS/Firehose"
#  metric_name         = "PartitionCountExceeded"
#  dimensions = {
#    DeliveryStreamName = aws_kinesis_firehose_delivery_stream.telemetry.name
#  }
#
#  period              = var.default_monitoring_period_in_seconds
#  statistic           = "Maximum"
#  threshold           = 0
#  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Telemetry Firehose had issues delivering data to S3 because too many partitions were active at the same time. Data that could not be saved will be stored in S3 error prefix in the same bucket (under a subprefix \"active-partition-count-exceeded/\")"
#  treat_missing_data  = "notBreaching"
#
#  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []
#
#  tags = {
#    application = "hydra-telemetry-aws-ingest"
#  }
#}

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
    alarm_type  = "athena_data_error"
  }
}


resource "aws_cloudwatch_metric_alarm" "unknown_extra_fields_saved" {
  alarm_name          = "${data.terraform_remote_state.game_account.outputs.account_name}-${terraform.workspace}-unknown_extra_fields_saved"
  alarm_description   = "${data.terraform_remote_state.game_account.outputs.account_name} ${terraform.workspace} Unknwon extra fields were saved to S3/Athena. Please check the data and model"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"

  namespace   = "HydraSkynet/TelemetryIngest"
  metric_name = "events_with_extra_fields"

  dimensions = {
    FunctionName = aws_lambda_function.telemetry.function_name
  }

  period                    = 60 * 60  # 1 hour
  statistic                 = "Sum"
  threshold                 = 0
  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.response_plans["data_not_ready_for_processing_response_plan_arn"]), var.response_plan_type) ? [local.response_plans["data_not_ready_for_processing_response_plan_arn"][var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
    # this is used by response plans to trigger the appropriate response
    alarm_type  = "unknown_extra_fields_saved"
  }
}
