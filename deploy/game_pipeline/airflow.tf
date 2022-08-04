locals {
  airflow_requirements_file_path = "./airflow_requirements.txt"
  verify_dbt_installation_file_path = "./verify_dbt_installation.py"
}

resource "aws_s3_object" "telemetry_airflow_requirements" {
  bucket = aws_s3_bucket.telemetry_airflow.bucket
  key    = "requirements.txt"
  source = local.airflow_requirements_file_path
  # We use source_hash in favor of etags since when kms encryption is enabled, the etag is not
  # set to the value computed by the aws_s3_object resource
  source_hash = filemd5(local.airflow_requirements_file_path)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_object" "verify_dbt_installation" {
  bucket = aws_s3_bucket.telemetry_airflow.bucket
  key    = "${aws_mwaa_environment.telemetry_airflow.dag_s3_path}verify_dbt_installation.py"
  source = local.verify_dbt_installation_file_path
  # We use source_hash in favor of etags since when kms encryption is enabled, the etag is not
  # set to the value computed by the aws_s3_object resource
  source_hash = filemd5(local.verify_dbt_installation_file_path)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_mwaa_environment" "telemetry_airflow" {
  # Amazon MWAA automatically syncs new and changed objects from your Amazon S3 bucket to Amazon MWAA scheduler
  # and worker containers’ /usr/local/airflow/dags folder every 30 seconds,
  # preserving the Amazon S3 source’s file hierarchy, regardless of file type
  dag_s3_path        = "dags/"
  execution_role_arn = aws_iam_role.telemetry_airflow.arn
  name               = "${terraform.workspace}-telemetry_airflow"
  webserver_access_mode = "PUBLIC_ONLY"
  environment_class  = "mw1.small"
  max_workers        = 1
  min_workers        = 1
  schedulers         = 2
  weekly_maintenance_window_start = "SUN:21:00"
  airflow_version    = "2.2.2"
  # Your data is encrypted by default with a key that AWS owns and manages for you
#  kms_key            = "aws/airflow"
  requirements_s3_path = "requirements.txt"
  requirements_s3_object_version = aws_s3_object.telemetry_airflow_requirements.version_id

  network_configuration {
    security_group_ids = [aws_security_group.telemetry_airflow.id]
    subnet_ids         = [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id]
  }

  source_bucket_arn = aws_s3_bucket.telemetry_airflow.arn

  airflow_configuration_options = {
    "core.default_task_retries" = 16
    "core.parallelism"          = 1
  }

  logging_configuration {
    dag_processing_logs {
      enabled   = true
      log_level = var.airflow_log_level
    }

    scheduler_logs {
      enabled   = true
      log_level = var.airflow_log_level
    }

    task_logs {
      enabled   = true
      log_level = var.airflow_log_level
    }

    webserver_logs {
      enabled   = true
      log_level = var.airflow_log_level
    }

    worker_logs {
      enabled   = true
      log_level = var.airflow_log_level
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_log_group.airflow_telemetry_DAGProcessing,
    aws_cloudwatch_log_group.airflow_telemetry_Scheduler,
    aws_cloudwatch_log_group.airflow_telemetry_Task,
    aws_cloudwatch_log_group.airflow_telemetry_WebServer,
    aws_cloudwatch_log_group.airflow_telemetry_Worker,
  ]
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_DAGProcessing" {
  name              = "airflow-${terraform.workspace}-telemetry_airflow-DAGProcessing"
  retention_in_days = 60
  kms_key_id        = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Scheduler" {
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Scheduler"
  retention_in_days = 60
  kms_key_id        = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Task" {
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Task"
  retention_in_days = 60
  kms_key_id        = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_WebServer" {
  name              = "airflow-${terraform.workspace}-telemetry_airflow-WebServer"
  retention_in_days = 60
  kms_key_id        = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Worker" {
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Worker"
  retention_in_days = 60
  kms_key_id        = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_bucket" "telemetry_airflow" {
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-airflow-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_bucket_versioning" "telemetry_airflow" {
  bucket = aws_s3_bucket.telemetry_airflow.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_airflow" {
  bucket = aws_s3_bucket.telemetry_airflow.id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_airflow" {
  bucket = aws_s3_bucket.telemetry_airflow.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }

    bucket_key_enabled = true
  }
}

resource "aws_iam_role" "telemetry_airflow" {
  name               = "${terraform.workspace}-telemetry_airflow"
  assume_role_policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": ["airflow.amazonaws.com","airflow-env.amazonaws.com"]
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_role_policy" "telemetry_airflow" {
  name = "${terraform.workspace}-telemetry_airflow"
  role = aws_iam_role.telemetry_airflow.id

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "airflow:PublishMetrics",
            "Resource": "arn:aws:airflow:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:environment/${terraform.workspace}-telemetry_airflow"
        },
        { 
            "Effect": "Deny",
            "Action": "s3:ListAllMyBuckets",
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow.bucket}",
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow.bucket}/*"
            ]
        },
        { 
            "Effect": "Allow",
            "Action": [ 
                "s3:GetObject*",
                "s3:GetBucket*",
                "s3:List*"
            ],
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow.bucket}",
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow.bucket}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "logs:CreateLogStream",
                "logs:CreateLogGroup",
                "logs:PutLogEvents",
                "logs:GetLogEvents",
                "logs:GetLogRecord",
                "logs:GetLogGroupFields",
                "logs:GetQueryResults"
            ],
            "Resource": [
                "arn:aws:logs:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:log-group:airflow-${terraform.workspace}-telemetry_airflow-*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "logs:DescribeLogGroups"
            ],
            "Resource": [
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetAccountPublicAccessBlock"
            ],
            "Resource": [
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": "cloudwatch:PutMetricData",
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "sqs:ChangeMessageVisibility",
                "sqs:DeleteMessage",
                "sqs:GetQueueAttributes",
                "sqs:GetQueueUrl",
                "sqs:ReceiveMessage",
                "sqs:SendMessage"
            ],
            "Resource": "arn:aws:sqs:${var.pipeline_region}:*:airflow-celery-*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "kms:Decrypt",
                "kms:DescribeKey",
                "kms:GenerateDataKey*",
                "kms:Encrypt"
            ],
            "NotResource": "arn:aws:kms:*:${data.aws_caller_identity.current.account_id}:key/*",
            "Condition": {
                "StringLike": {
                    "kms:ViaService": [
                        "sqs.${var.pipeline_region}.amazonaws.com"
                    ]
                }
            }
        }
    ]
}
)
}
