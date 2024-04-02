
resource "aws_iam_role" "telemetry_lambda" {
  name               = "${terraform.workspace}-telemetry_lambda"
  assume_role_policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
)

  tags = {
    # used by SCP to identify who can have access to log groups flagged as "contains-pii = true"
    access-pii   = true
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "cloudwatch_insights_telemetry_lambda" {
  count      = var.enable_lambda_insights ? 1 : 0
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLambdaInsightsExecutionRolePolicy"
  role       = aws_iam_role.telemetry_lambda.name
}

# TODO restrict those permissions
resource "aws_iam_role_policy_attachment" "kinesis_telemetry_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonKinesisFullAccess"
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_role_policy_attachment" "dynamodb_telemetry_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess"
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_role_policy_attachment" "xray_telemetry_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess"
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_role_policy_attachment" "cloudwatch_telemetry_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_role_policy_attachment" "athena_glue_access_lambda" {
  policy_arn = aws_iam_policy.athena_glue_access.arn
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_role_policy_attachment" "kms_access_lambda" {
  policy_arn = aws_iam_policy.kms_access.arn
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_policy" "kms_access" {
  name = "${terraform.workspace}-kms_lambda"

  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "kms:GenerateDataKey"
            ],
            "Resource": [
                aws_kms_key.ingest_app_data_encryption.arn
            ]
        },
    ]
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "secretsmanager_access_lambda" {
  policy_arn = aws_iam_policy.secretsmanager_access.arn
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_policy" "secretsmanager_access" {
  name = "${terraform.workspace}-secretsmanager_lambda"

  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "secretsmanager:GetRandomPassword"
            ],
            "Resource": "*"
        }
    ]
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "app_config_telemetry_lambda" {
  count      = var.use_dynamic_configuration_for_telemetry_api ? 1 : 0
  policy_arn = aws_iam_policy.app_config_lambda[0].arn
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_policy" "app_config_lambda" {
  count      = var.use_dynamic_configuration_for_telemetry_api ? 1 : 0
  name = "${terraform.workspace}-app_config_lambda"

  policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Action": [
                    "appconfig:StartConfigurationSession",
                    "appconfig:GetLatestConfiguration",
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


resource "aws_iam_role_policy_attachment" "network_telemetry_lambda" {
  policy_arn = aws_iam_policy.network_lambda.arn
  role       = aws_iam_role.telemetry_lambda.name
}

resource "aws_iam_policy" "network_lambda" {
  name = "${terraform.workspace}-network_lambda"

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

resource "aws_iam_role_policy" "s3_telemetry_lambda" {
  name = "${terraform.workspace}-s3_telemetry_lambda"
  role = aws_iam_role.telemetry_lambda.id

  policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "s3:*"
      ],
      "Resource": [
        aws_s3_bucket.telemetry.arn,
        "${aws_s3_bucket.telemetry.arn}/*"
      ]
    }
  ]
}
)
}

resource "aws_lambda_permission" "telemetry_api_lambda_permission" {
  statement_id  = "telemetry_api_lambda_permission"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry.function_name
  principal     = "apigateway.amazonaws.com"

  # The /*/*/* part allows invocation from any stage, method and resource path
  # within API Gateway REST API.
  source_arn = "${aws_api_gateway_rest_api.telemetry.execution_arn}/*/*/*"
}

resource "aws_lambda_permission" "telemetry_api_lambda_alias_permission" {
  statement_id  = "telemetry_api_lambda_permission"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry.function_name
  principal     = "apigateway.amazonaws.com"
  qualifier     = aws_lambda_alias.telemetry.name

  # The /*/*/* part allows invocation from any stage, method and resource path
  # within API Gateway REST API.
  source_arn = "${aws_api_gateway_rest_api.telemetry.execution_arn}/*/*/*"
}

locals {
  external_integration_schemas_prefix = "exports"
}

# used by API lambda, partition manager lambda and DBT on ECS
resource "aws_iam_policy" "athena_glue_access" {
  name = "${terraform.workspace}-athena_glue_access"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "athena:*"
            ],
            "Resource": [
                aws_athena_workgroup.telemetry.arn
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
              "glue:BatchCreatePartition",
              "glue:BatchDeletePartition",
              "glue:BatchGetPartition",
              "glue:CreateDatabase",
              "glue:TagResource",
              "glue:CreateTable",
              "glue:CreateUserDefinedFunction",
              "glue:DeleteDatabase",
              "glue:DeletePartition",
              "glue:DeleteTable",
              "glue:DeleteUserDefinedFunction",
              "glue:GetDatabase",
              "glue:GetDatabases",
              "glue:GetPartition",
              "glue:GetPartitions",
              "glue:GetTable",
              "glue:GetTables",
              "glue:GetUserDefinedFunction",
              "glue:GetUserDefinedFunctions",
              "glue:UpdateDatabase",
              "glue:UpdatePartition",
              "glue:UpdateTable",
              "glue:UpdateUserDefinedFunction",
              "glue:BatchDeleteTable",
              "glue:CreatePartition",
            ],
            "Resource": [
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.telemetry.name}",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:database/${local.external_integration_schemas_prefix}/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.processed.name}",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.processed_ci_cd.name}",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.processed_dev.name}",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.telemetry.name}/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:table/${local.external_integration_schemas_prefix}/*/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.processed.name}/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.processed_ci_cd.name}/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.processed_dev.name}/*",
                "arn:aws:glue:${var.environment_region}:${data.aws_caller_identity.current.account_id}:catalog"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetBucketLocation",
                "s3:GetObject",
                "s3:ListBucket",
                "s3:ListBucketMultipartUploads",
                "s3:ListMultipartUploadParts",
            ],
            "Resource": [
                aws_s3_bucket.telemetry.arn,
                "${aws_s3_bucket.telemetry.arn}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:AbortMultipartUpload",
                "s3:PutObject",
                "s3:DeleteObject*"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}/${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/*"
            ]
        }
    ]
}
)

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_iam_role" "telemetry_s3_replication_for_batch_operations" {
  name = "${terraform.workspace}-telemetry_s3_replication_for_batch_operations"
  assume_role_policy = jsonencode(
  {
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "batchoperations.s3.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
  }
)
}

resource "aws_iam_role_policy_attachment" "telemetry_s3_replication_for_batch_operations" {
  role       = aws_iam_role.telemetry_s3_replication_for_batch_operations.name
  policy_arn = aws_iam_policy.telemetry_s3_replication_for_batch_operations.arn
}

resource "aws_iam_policy" "telemetry_s3_replication_for_batch_operations" {
  name = "${terraform.workspace}-telemetry_s3_replication_for_batch_operations"

  policy = jsonencode(
    {
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:InitiateReplication"
            ],
            "Resource": "${aws_s3_bucket.telemetry.arn}/*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:GetObjectVersion"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetReplicationConfiguration",
                "s3:PutInventoryConfiguration"
            ],
            "Resource": aws_s3_bucket.telemetry.arn
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject"
            ],
            "Resource": "${aws_s3_bucket.telemetry.arn}/*"
        }
    ]
}
  )

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_iam_role" "glue_partition_manager_lambda" {
  name               = "${terraform.workspace}-glue_partition_manager_lambda"
  assume_role_policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
)

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_iam_role_policy_attachment" "xray_glue_partition_manager_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess"
  role       = aws_iam_role.glue_partition_manager_lambda.name
}

resource "aws_iam_role_policy_attachment" "cloudwatch_glue_partition_manager_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.glue_partition_manager_lambda.name
}

resource "aws_iam_role_policy_attachment" "athena_glue_access_glue_partition_manager_lambda" {
  policy_arn = aws_iam_policy.athena_glue_access.arn
  role       = aws_iam_role.glue_partition_manager_lambda.name
}

resource "aws_iam_role_policy_attachment" "network_glue_partition_manager_lambda" {
  policy_arn = aws_iam_policy.network_lambda.arn
  role       = aws_iam_role.glue_partition_manager_lambda.name
}

resource "aws_iam_role_policy_attachment" "sqs_glue_partition_manager_lambda" {
  policy_arn = aws_iam_policy.sqs_glue_partition_manager_lambda.arn
  role       = aws_iam_role.glue_partition_manager_lambda.name
}

resource "aws_iam_policy" "sqs_glue_partition_manager_lambda" {
  name = "${terraform.workspace}-sqs_glue_partition_manager_lambda"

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
            "Resource": aws_sqs_queue.glue_partition_manager.arn
        }
    ]
}
)

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

module "gcp_connector" {

  count = var.create_gcp_connection ? 1 : 0
  source = "../modules/gcp-connector-role"

  # todo: should this be a variable?
  read_s3_bucket_arn = aws_s3_bucket.telemetry.arn
  google_auds = var.google_auds

}