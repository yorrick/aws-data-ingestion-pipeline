resource "aws_s3_bucket_notification" "glue_partition_manager" {
  bucket = var.bucket

  dynamic "topic" {
    for_each = var.notification_prefixes
    content {
      topic_arn     = aws_sns_topic.data_notifications.arn
      events        = var.s3_events_type
      filter_prefix = topic.value
      #    filter_suffix = ".gz"
    }
  }

  eventbridge = true
}

resource "aws_sns_topic" "data_notifications" {
  name         = "${terraform.workspace}-data_notifications"
  display_name = "Data notifications from ${var.bucket} (${terraform.workspace})"
  kms_master_key_id = aws_kms_key.sns_key.arn
  # enabling tracing for SNS topic will help us debug potential issues with SNS/SQS/Lambda integration
  tracing_config = "Active"

  sqs_success_feedback_role_arn = aws_iam_role.sns_role.arn
  sqs_success_feedback_sample_rate = 100

  # rate is 100% for failures (not configurable)
  sqs_failure_feedback_role_arn = aws_iam_role.sns_role.arn
  tags = var.tags
}

resource "aws_kms_key" "sns_key" {
  description = "SNS key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true
  tags = var.tags
}

resource "aws_kms_alias" "sns_key" {
  name          = "alias/sns-${terraform.workspace}"
  target_key_id = aws_kms_key.sns_key.key_id
}

resource "aws_kms_key_policy" "sns_key" {
  key_id = aws_kms_key.sns_key.id
  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Principal" : {
            "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          },
          "Action" : "kms:*",
          "Resource" : "*"
        },
        {
          "Sid": "Allow S3 to use the key",
          "Effect": "Allow",
          "Principal": {
            "Service": "s3.amazonaws.com"
          },
          "Action": [
            "kms:GenerateDataKey",
            "kms:Decrypt"
          ],
          "Resource": aws_kms_key.sns_key.arn,
          "Condition": {
            "StringEquals": {
              "aws:SourceAccount": data.aws_caller_identity.current.account_id
            },
          }
        },
      ]
    }
  )
}

resource "aws_sns_topic_policy" "data_notifications" {
  arn    = aws_sns_topic.data_notifications.arn
  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Sid" : "s3_publish",
          "Effect" : "Allow",
          "Principal" : { "Service": "s3.amazonaws.com" },
          "Action" : "SNS:Publish",
          "Resource" : aws_sns_topic.data_notifications.arn,
          "Condition" : {
            "ArnLike": {
              "aws:SourceArn": "arn:aws:s3:*:*:${var.bucket}"
            },
            "StringEquals": {
                "aws:SourceAccount": data.aws_caller_identity.current.account_id
            }
          }
        }
      ]
    }
  )
}


resource "aws_iam_role" "sns_role" {
  name = "${terraform.workspace}-sns_role"
  assume_role_policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
      {
        "Action": "sts:AssumeRole",
        "Principal": {
          "Service": "sns.amazonaws.com"
        },
        "Effect": "Allow",
        "Sid": ""
      }
    ]
  })
  tags = var.tags
}

resource "aws_iam_policy" "sns_role" {
  name = "${terraform.workspace}-sns_role"

  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents",
                "logs:PutMetricFilter",
                "logs:PutRetentionPolicy"
            ],
            "Resource": [
                "*"
            ]
        }
    ]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "sns_role" {
  role       = aws_iam_role.sns_role.name
  policy_arn = aws_iam_policy.sns_role.arn
}
