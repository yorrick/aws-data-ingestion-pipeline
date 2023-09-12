data "archive_file" "partition_name_extractor" {
  type        = "zip"
  output_path = "/tmp/partition_name_extractor.zip"

  source {
    content  = templatefile("${path.module}/templates/partition_name_extractor.py.tmpl", {
      queue_url = aws_sqs_queue.data_compaction.url
    })
    filename = "python/apiCanaryBlueprint.py"  # needs to be in "python" for canaries to find it.
  }
}

resource "aws_sns_topic_subscription" "partition_name_extractor" {
  topic_arn = module.data_sns_notifications.sns_topic_arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.partition_name_extractor.arn
}

resource "aws_lambda_permission" "partition_name_extractor" {
  statement_id  = "${terraform.workspace}-partition_name_extractor"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.partition_name_extractor.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = module.data_sns_notifications.sns_topic_arn
}

resource "aws_lambda_function" "partition_name_extractor" {
  function_name    = "${terraform.workspace}-partition_name_extractor"
  handler          = "partition_name_extractor.lambda_handler"
  runtime          = "python3.10"
  filename         = data.archive_file.partition_name_extractor.output_path
  source_code_hash = data.archive_file.partition_name_extractor.output_base64sha256
  role             = aws_iam_role.partition_name_extractor.arn
}

resource "aws_iam_role" "partition_name_extractor" {
  name = "${terraform.workspace}-partition_name_extractor"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "partition_name_extractor" {
  name = "${terraform.workspace}-partition_name_extractor"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Effect   = "Allow"
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Action = [
          "sqs:SendMessage",
        ]
        Effect   = "Allow"
        Resource = aws_sqs_queue.data_compaction.arn
      }
    ]
  })
  role   = aws_iam_role.partition_name_extractor.id
}

resource "aws_sqs_queue" "data_compaction" {
  name = "${terraform.workspace}-data_compaction.fifo"

  fifo_queue = true
  # use a delay do data compaction is not triggered too often
  delay_seconds = 15 * 60
  content_based_deduplication = true
  # use message group to limit concurrency to 1 per partition/s3 path we are going to compact)
  deduplication_scope   = "messageGroup"
  fifo_throughput_limit = "perMessageGroupId"

  message_retention_seconds = 14 * 24 * 60 * 60

  # TODO
  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
#  visibility_timeout_seconds = aws_lambda_function.glue_partition_manager.timeout * 6

  redrive_policy = jsonencode({
    "deadLetterTargetArn" : aws_sqs_queue.data_compaction_dlq.arn,
    "maxReceiveCount" : 10
  })

  sqs_managed_sse_enabled = true

  tags = {
      application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_sqs_queue" "data_compaction_dlq" {
  name = "${terraform.workspace}-data_compaction_dlq.fifo"

  # do not delay messages
  delay_seconds = 0

  # 14 days (maximum) for DLQ
  message_retention_seconds = 14 * 24 * 60 * 60

  # TODO
  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
#  visibility_timeout_seconds = aws_lambda_function.glue_partition_manager.timeout * 6

  # https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-subscribe-queue-sns-topic.html
  fifo_queue              = true
  sqs_managed_sse_enabled = true

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}