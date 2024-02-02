
module "data_sns_notifications" {
  source = "../modules/s3-notifications"

  bucket = aws_s3_bucket.telemetry.id
  notification_prefixes = [
    "${var.output_prefix}/",
    "${var.exports_output_prefix}/",
  ]
  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_sns_topic_subscription" "glue_partition_manager" {
  topic_arn = module.data_sns_notifications.sns_topic_arn
  protocol  = "sqs"
  endpoint  = aws_sqs_queue.glue_partition_manager.arn

  # Is a DLQ useful here? If sending from SNS to SQS fails, sending from SNS to SQS DLQ will probably fail too.
  # Also, while the notification is lost, we can still re-trigger notifications from S3
  # redrive_policy = ""

  raw_message_delivery = true
}


# for consuming lambda will be 1 (one lambda per group)
resource "aws_sqs_queue" "glue_partition_manager" {
  name = "${terraform.workspace}-glue_partition_manager"

  # do not delay messages for now, in case the lambda is called too often we could add a small delay,
  # since it's more efficient to process messages by batches
  # https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-delay-queues.html
  delay_seconds = 0

  # 14 days (maximum)
  message_retention_seconds = 14 * 24 * 60 * 60

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  # in our case we know that Throttling errors will not happen since we limit concurrency at the SQS => Lambda level and Lambda has reserved concurrency
  visibility_timeout_seconds = local.maximum_batching_window_in_seconds + aws_lambda_function.glue_partition_manager.timeout + 30

  # FIFO queues are not supported for S3 event notifications, so we need to use a standard queue
  fifo_queue     = false
  redrive_policy = jsonencode({
    "deadLetterTargetArn" : aws_sqs_queue.glue_partition_manager_dlq.arn,
    "maxReceiveCount" : 10
  })

  sqs_managed_sse_enabled = true

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_sqs_queue" "glue_partition_manager_dlq" {
  name = "${terraform.workspace}-glue_partition_manager_dlq"

  # do not delay messages
  delay_seconds = 0

  # 14 days (maximum) for DLQ
  message_retention_seconds = 14 * 24 * 60 * 60

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  visibility_timeout_seconds = aws_lambda_function.glue_partition_manager.timeout * 6

  # https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-subscribe-queue-sns-topic.html
  fifo_queue              = false
  sqs_managed_sse_enabled = true

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_sqs_queue_policy" "glue_partition_manager" {
  queue_url = aws_sqs_queue.glue_partition_manager.id

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Principal" : "*",
          "Action" : "SQS:SendMessage",
          "Resource" : aws_sqs_queue.glue_partition_manager.arn,
          "Condition" : {
            "ArnEquals" : {
              "aws:SourceArn" : module.data_sns_notifications.sns_topic_arn
            }
          }
        }
      ]
    }
  )
}

locals {
  maximum_batching_window_in_seconds = 1
}

resource "aws_lambda_event_source_mapping" "glue_partition_manager" {
  event_source_arn = aws_sqs_queue.glue_partition_manager.arn
  function_name    = aws_lambda_function.glue_partition_manager.arn

  # max batch size, to improve performance
  batch_size = 100
  maximum_batching_window_in_seconds = local.maximum_batching_window_in_seconds
  enabled    = true

  # limit the number of concurrent executions at SQS => Lambda level (better than limiting concurrency at Lambda level which leads to throttling)
  scaling_config {
    maximum_concurrency = var.glue_partition_manager_maximum_concurrency
  }
}
