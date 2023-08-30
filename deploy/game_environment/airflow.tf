locals {
  airflow_requirements_file_path = "./airflow_requirements.txt"
}

resource "aws_s3_object" "telemetry_airflow_requirements" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = aws_s3_bucket.telemetry_airflow[count.index].bucket
  key    = "requirements.txt"
  source = local.airflow_requirements_file_path
  # We use source_hash in favor of etags since when kms encryption is enabled, the etag is not
  # set to the value computed by the aws_s3_object resource
  source_hash = filemd5(local.airflow_requirements_file_path)

#  tags = {
#    #  }
}

locals {
  az_number = var.create_airflow_resources ? 3 : 1
  airflow_subnets = [for az in slice(var.availability_zones, 0, local.az_number - 1): aws_subnet.airflow_private_with_internet_access[az]]
}

resource "aws_mwaa_environment" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  # Amazon MWAA automatically syncs new and changed objects from your Amazon S3 bucket to Amazon MWAA scheduler
  # and worker containers’ /usr/local/airflow/dags folder every 30 seconds,
  # preserving the Amazon S3 source’s file hierarchy, regardless of file type
  dag_s3_path        = "dags/"
  execution_role_arn = aws_iam_role.telemetry_airflow[count.index].arn
  name               = "${terraform.workspace}-telemetry_airflow"
  webserver_access_mode = "PUBLIC_ONLY"
  environment_class  = "mw1.small"
  max_workers        = 1
  min_workers        = 1
  schedulers         = 2
  weekly_maintenance_window_start = "SUN:21:00"
  airflow_version    = "2.5.1"
  # Your data is encrypted by default with a key that AWS owns and manages for you
#  kms_key            = "aws/airflow"
  requirements_s3_path = "requirements.txt"
#  requirements_s3_object_version = aws_s3_object.telemetry_airflow_requirements[count.index].version_id

  network_configuration {
    security_group_ids = [aws_security_group.telemetry_airflow[count.index].id]
    subnet_ids         = [for subnet in local.airflow_subnets: subnet.id]
  }

  source_bucket_arn = aws_s3_bucket.telemetry_airflow[count.index].arn

  airflow_configuration_options = {
    "core.default_task_retries" = 16
    "core.parallelism"          = 1
    # Will be given as "AIRFLOW__CORE__DBT_TARGET_PATH" in MWAA environment variables
    # See https://docs.aws.amazon.com/mwaa/latest/userguide/configuring-env-variables.html#configuring-env-variables-reference
    "core.dbt_target_path"      = "/usr/local/airflow/tmp/target"
    "core.dbt_target"           = "prod"
    "core.bucket_name"          = aws_s3_bucket.telemetry.bucket
    "core.account_name"         = data.terraform_remote_state.game_account.outputs.account_name
    "core.airflow_bucket_name"  = aws_s3_bucket.telemetry_airflow[0].bucket
    "core.athena_schema"        = aws_athena_database.processed.name
    "core.athena_workgroup"     = aws_athena_workgroup.telemetry.name
    "core.product_name"         = var.product_name
    "core.whitelabel"           = var.dbt_whitelabel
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
    application = "hydra-telemetry-aws-processing"
  }

  depends_on = [
    aws_cloudwatch_log_group.airflow_telemetry_DAGProcessing,
    aws_cloudwatch_log_group.airflow_telemetry_Scheduler,
    aws_cloudwatch_log_group.airflow_telemetry_Task,
    aws_cloudwatch_log_group.airflow_telemetry_WebServer,
    aws_cloudwatch_log_group.airflow_telemetry_Worker,
  ]

  lifecycle {
    ignore_changes = [requirements_s3_path, requirements_s3_object_version]
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_DAGProcessing" {
  count = var.create_airflow_resources ? 1 : 0
  name              = "airflow-${terraform.workspace}-telemetry_airflow-DAGProcessing"
  retention_in_days = 60
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Scheduler" {
  count = var.create_airflow_resources ? 1 : 0
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Scheduler"
  retention_in_days = 60
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Task" {
  count = var.create_airflow_resources ? 1 : 0
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Task"
  retention_in_days = 60
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_WebServer" {
  count = var.create_airflow_resources ? 1 : 0
  name              = "airflow-${terraform.workspace}-telemetry_airflow-WebServer"
  retention_in_days = 60
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_cloudwatch_log_group" "airflow_telemetry_Worker" {
  count = var.create_airflow_resources ? 1 : 0
  name              = "airflow-${terraform.workspace}-telemetry_airflow-Worker"
  retention_in_days = 60
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_s3_bucket" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-airflow-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_s3_bucket_ownership_controls" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = aws_s3_bucket.telemetry_airflow[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = aws_s3_bucket.telemetry_airflow[count.index].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = aws_s3_bucket.telemetry_airflow[count.index].id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  bucket = aws_s3_bucket.telemetry_airflow[count.index].bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }

    bucket_key_enabled = true
  }
}

resource "aws_iam_role" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  name               = "${terraform.workspace}-telemetry_airflow"
  assume_role_policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": ["airflow.amazonaws.com", "airflow-env.amazonaws.com"]
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
)

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_iam_role_policy_attachment" "telemetry_airflow" {
  count = var.create_airflow_resources ? 1 : 0
  role       = aws_iam_role.telemetry_airflow[count.index].name
  policy_arn = aws_iam_policy.athena_glue_access.arn
}

resource "aws_iam_policy" "airflow_access" {
  count = var.create_airflow_resources ? 1 : 0
  name = "${terraform.workspace}-airflow_access"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Action": [
              "airflow:UpdateEnvironment",
              "airflow:GetEnvironment"
            ],
            "Effect": "Allow",
            "Resource": [
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:*"
            ],
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[count.index].bucket}",
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[count.index].bucket}/*"
            ]
        },
    ]
}
)

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

resource "aws_iam_role_policy_attachment" "telemetry_airflow_airflow_access" {
  count = var.create_airflow_resources ? 1 : 0
  role = aws_iam_role.telemetry_airflow[count.index].id
  policy_arn = aws_iam_policy.airflow_access[count.index].arn
}

resource "aws_iam_role_policy_attachment" "telemetry_airflow_mwaa" {
  count = var.create_airflow_resources ? 1 : 0
  role = aws_iam_role.telemetry_airflow[count.index].id
  policy_arn = aws_iam_policy.mwaa[count.index].arn
}

resource "aws_iam_policy" "mwaa" {
  count = var.create_airflow_resources ? 1 : 0
  name = "${terraform.workspace}-mwaa"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "airflow:PublishMetrics",
            "Resource": "arn:aws:airflow:${var.environment_region}:${data.aws_caller_identity.current.account_id}:environment/${terraform.workspace}-telemetry_airflow"
        },
        {
            "Effect": "Deny",
            "Action": "s3:ListAllMyBuckets",
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[count.index].bucket}",
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[count.index].bucket}/*"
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
                "arn:aws:logs:${var.environment_region}:${data.aws_caller_identity.current.account_id}:log-group:airflow-${terraform.workspace}-telemetry_airflow-*"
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
            "Resource": "arn:aws:sqs:${var.environment_region}:*:airflow-celery-*"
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
                        "sqs.${var.environment_region}.amazonaws.com"
                    ]
                }
            }
        }
    ]
}
)
}
