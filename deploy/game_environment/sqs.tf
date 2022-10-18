# a FIFO queue for S3 events will have all events in the same group (MessageGroupId) so parallelism level
# for consuming lambda will be 1 (one lambda per group)
resource "aws_sqs_queue" "glue_partition_manager" {
  name = "${terraform.workspace}-glue_partition_manager.fifo"

  # do not delay messages
  delay_seconds = 0

  # 14 days (maximum)
  message_retention_seconds = 14 * 24 * 60 * 60

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  visibility_timeout_seconds = aws_lambda_function.glue_partition_manager.timeout * 6

  fifo_queue = true

  redrive_policy = "{\"deadLetterTargetArn\":\"${aws_sqs_queue.glue_partition_manager_dlq.arn}\",\"maxReceiveCount\":10}"
}

resource "aws_sqs_queue" "glue_partition_manager_dlq" {
  name = "${terraform.workspace}-glue_partition_manager_dlq.fifo"

  # do not delay messages
  delay_seconds = 0

  # 14 days (maximum) for DLQ
  message_retention_seconds = 14 * 24 * 60 * 60

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  visibility_timeout_seconds = aws_lambda_function.glue_partition_manager.timeout * 6

  # https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-subscribe-queue-sns-topic.html
  fifo_queue = true
}

resource "aws_sqs_queue_policy" "glue_partition_manager" {
  queue_url = aws_sqs_queue.glue_partition_manager.id

  policy = jsonencode(
{
 "Version": "2012-10-17",
 "Statement": [
    {
      "Effect": "Allow",
      "Principal": "*",
      "Action": "SQS:SendMessage",
      "Resource": "${aws_sqs_queue.glue_partition_manager.arn}",
      "Condition": {
        "ArnEquals": {
           "aws:SourceArn": aws_s3_bucket.telemetry.arn
        }
      }
    }
 ]
}
)
}

resource "aws_lambda_event_source_mapping" "glue_partition_manager" {
  event_source_arn = aws_sqs_queue.glue_partition_manager.arn
  function_name    = aws_lambda_function.glue_partition_manager.arn

  batch_size = 10
  enabled    = true
}
