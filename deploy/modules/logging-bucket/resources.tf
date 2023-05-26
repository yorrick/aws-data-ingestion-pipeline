locals {
  recursive_logs_prefix = "recursive-logs"
}

# TODO put lifecycle configs on logging bucket, retain data for 6 years?
module "s3_logging_bucket" {
  source = "../../modules/s3-bucket"
  bucket_name = var.logging_bucket_name
  bucket_policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Sid" : "S3ServerAccessLogsPolicy",
          "Effect" : "Allow",
          "Principal" : {
            "Service" : "logging.s3.amazonaws.com"
          },
          "Action" : [
            "s3:PutObject"
          ],
          "Resource" : [
            "arn:aws:s3:::${var.logging_bucket_name}/${var.logs_prefix}/*",
            "arn:aws:s3:::${var.logging_bucket_name}/${local.recursive_logs_prefix}/*",
          ],
          "Condition" : {
            "StringEquals" : {
              "aws:SourceAccount" : data.aws_caller_identity.current.account_id
            }
          }
        },
        {
            "Sid": "AllowSSLRequestsOnly",
            "Action": "s3:*",
            "Effect": "Deny",
            "Resource": [
              "arn:aws:s3:::${var.logging_bucket_name}",
              "arn:aws:s3:::${var.logging_bucket_name}/*",
            ],
            "Condition": {
                "Bool": {
                     "aws:SecureTransport": "false"
                }
            },
           "Principal": "*"
        }
      ]
    }
  )

  providers = {
    # give default provider, it is not used since backups are not enabled
    aws.backup = aws
  }
}

# S3_BUCKET_LOGGING_ENABLED config rule does not allow to ignore buckets, which means that to satisfy the rule we need to
# enable logging on logging bucket, which is not ideal (https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-server-access-logging.html, "delivering logs to the source bucket will cause an infinite loop of logs and is not recommended"). We can offset the infinite loop by deleting the files very quickly so bucket does not grow for no reason.
# The alternative is to create a custom rule that ignores buckets tagged with a specific value for instance.
# OR to enable Cloudtrail logging for logging buckets (Cloudtrail data events can be expensive but with a low volume it should be fine)
resource "aws_s3_bucket_logging" "log_bucket_recursive_logging" {
  bucket = var.logging_bucket_name
  target_bucket = var.logging_bucket_name
  target_prefix = "${local.recursive_logs_prefix}/"

  provider = aws
}

resource "aws_s3_bucket_lifecycle_configuration" "log_bucket_delete_logs" {
  bucket = var.logging_bucket_name

  rule {
    id = "expire-logs-after-1-days"

    filter {
      prefix = "${local.recursive_logs_prefix}/"
    }

    expiration {
      days                         = 1
      expired_object_delete_marker = false
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }

    status = "Enabled"
  }

  provider = aws
}
