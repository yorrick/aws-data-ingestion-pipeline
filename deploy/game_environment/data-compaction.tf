# TODO add tags to all resources

data "archive_file" "partition_name_extractor" {
  type        = "zip"
  output_path = "/tmp/partition_name_extractor.zip"

  source {
    content  = templatefile("${path.module}/templates/partition_name_extractor.py.tmpl", {
      queue_url = aws_sqs_queue.data_compaction.url
    })
    filename = "partition_name_extractor.py"  # needs to be in "python" for canaries to find it.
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

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_cloudwatch_log_group" "partition_name_extractor" {
  name              = "/aws/lambda/${aws_lambda_function.partition_name_extractor.function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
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

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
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

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  # in our case we know that Throttling errors will not happen since we limit concurrency at the SQS => Lambda level and Lambda has reserved concurrency
  visibility_timeout_seconds = local.maximum_batching_window_in_seconds + local.data_compactor_timeout_in_seconds + 30

  redrive_policy = jsonencode({
    "deadLetterTargetArn" : aws_sqs_queue.data_compaction_dlq.arn,
    # If the ReceiveCount for a message exceeds the maximum receive count for the queue, Amazon SQS moves the message to the associated DLQ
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

  # set the source queue's visibility timeout to at least six times the timeout that you configure on your function.
  # https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html
  visibility_timeout_seconds = local.data_compactor_timeout_in_seconds * 6

  # https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-subscribe-queue-sns-topic.html
  fifo_queue              = true
  sqs_managed_sse_enabled = true

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

locals {
  maximum_batching_window_in_seconds = 0
  data_compactor_reserved_concurrency = 1000
}

resource "aws_lambda_event_source_mapping" "data_compactor" {
  event_source_arn = aws_sqs_queue.data_compaction.arn
  function_name    = aws_lambda_function.data_compactor.arn

  # compact data for a single partition at a time
#  TODO get multiple messages from SQS at once, since they will all contain the same partition name (this will avoid calling the lambda function multiple times for nothing)
  batch_size = 1
  maximum_batching_window_in_seconds = local.maximum_batching_window_in_seconds
  enabled    = false

  # limit the number of concurrent executions at SQS => Lambda level (better than limiting concurrency at Lambda level which leads to throttling)
  scaling_config {
    maximum_concurrency = local.data_compactor_reserved_concurrency
  }

  depends_on = [aws_iam_role_policy_attachment.data_compactor_sqs]
}


locals {
  data_compactor_timeout_in_seconds = 60 * 15
}

resource "aws_lambda_function" "data_compactor" {
  function_name    = "${terraform.workspace}-data_compactor"
  handler          = "data_compactor.data_compactor.lambda_handler"
  runtime          = "python3.10"
  memory_size      = 512
  timeout          = local.data_compactor_timeout_in_seconds
  role             = aws_iam_role.data_compactor.arn
  reserved_concurrent_executions = local.data_compactor_reserved_concurrency

  s3_bucket = "${var.artifacts_bucket_prefix}.${data.aws_region.current.name}"
  s3_key     = var.data_compactor_bootstrap_zip_file_name

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.telemetry.bucket
      LOGGING_LEVEL = "INFO"
      # 50 MB
      MAX_FILE_SIZE_IN_KB = tostring(50 * 1024)
    }
  }

  lifecycle {
    ignore_changes = [s3_bucket, s3_key]
  }

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.private_without_internet_access: subnet.id]
    security_group_ids = [
      aws_security_group.lambda_sg.id
    ]
  }

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_cloudwatch_log_group" "data_compactor" {
  name              = "/aws/lambda/${aws_lambda_function.data_compactor.function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}


resource "aws_iam_role" "data_compactor" {
  name = "${terraform.workspace}-data_compactor"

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

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy" "data_compactor_cloudwatch" {
  name = "${terraform.workspace}-data_compactor"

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
    ]
  })
  role   = aws_iam_role.data_compactor.id
}

resource "aws_iam_role_policy_attachment" "data_compactor_sqs" {
  role       = aws_iam_role.data_compactor.name
  policy_arn = aws_iam_policy.data_compactor_sqs.arn
}

resource "aws_iam_policy" "data_compactor_sqs" {
  name = "${terraform.workspace}-data_compactor_sqs"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
              "sqs:ReceiveMessage",
              "sqs:DeleteMessage",
              "sqs:GetQueueAttributes"
            ],
            "Resource": aws_sqs_queue.data_compaction.arn
        }
    ]
}
)

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "data_compactor_s3" {
  role       = aws_iam_role.data_compactor.name
  policy_arn = aws_iam_policy.data_compactor_s3.arn
}

resource "aws_iam_policy" "data_compactor_s3" {
  name = "${terraform.workspace}-data_compactor_s3"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
              "s3:GetObject",
              "s3:ListBucket",
              "s3:CreateMultipartUpload",
              "s3:PutObject",
            ],
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}/*",
                "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}"
            ]
        }
    ]
}
)

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "data_compactor_network" {
  policy_arn = aws_iam_policy.data_compactor_network.arn
  role       = aws_iam_role.data_compactor.name
}

resource "aws_iam_policy" "data_compactor_network" {
  name = "${terraform.workspace}-data_compactor_network"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ec2:DescribeNetworkInterfaces",
                "ec2:CreateNetworkInterface",
                "ec2:DeleteNetworkInterface"
            ],
            "Resource": "*"
        }
    ]
}
)
  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}
