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
    tf_workspace = terraform.workspace
  }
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

resource "aws_iam_role_policy" "glue_telemetry_lambda" {
  name = "${terraform.workspace}-glue_telemetry_lambda"
  role = aws_iam_role.telemetry_lambda.id

  policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "glue:CreateTable",
        "glue:GetTable",
        "glue:DeleteTable",
        "glue:UpdateTable"
      ],
      "Resource": [
        "arn:aws:glue:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.telemetry.name}",
        "arn:aws:glue:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.telemetry.name}/*",
        "arn:aws:glue:${var.pipeline_region}:${data.aws_caller_identity.current.account_id}:catalog"
      ]
    }
  ]
}
)
}

# Lambda functions that run in your VPC require ec2:DescribeNetworkInterfaces, ec2:CreateNetworkInterface, and ec2:DeleteNetworkInterface, so that it can provision and delete ENIs
resource "aws_iam_role_policy" "network_telemetry_lambda" {
  name = "${terraform.workspace}-network_telemetry_lambda"
  role = aws_iam_role.telemetry_lambda.id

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
        "${aws_s3_bucket.telemetry.arn}",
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

# used by databricks role
resource "aws_iam_policy" "databricks_athena_glue_access" {
  name = "${terraform.workspace}-databricks_athena_glue_access"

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
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
              "glue:BatchCreatePartition",
              "glue:BatchDeletePartition",
              "glue:BatchGetPartition",
              "glue:CreateDatabase",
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
                "*"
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
                "s3:AbortMultipartUpload",
                "s3:CreateBucket",
                "s3:PutObject"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}",
                "${aws_s3_bucket.telemetry.arn}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetBucketLocation",
                "s3:GetObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}",
                "${aws_s3_bucket.telemetry.arn}/*"
            ]
        }
    ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_user" "github_actions_dbt" {
  name = "${terraform.workspace}-github_hydra-telemetry-aws-processing"
}

resource "aws_iam_user_policy_attachment" "github_actions_dbt_athena" {
  user = aws_iam_user.github_actions_dbt.name
  policy_arn = aws_iam_policy.github_hydra-telemetry-aws-processing_athena.arn
}

resource "aws_iam_user_policy_attachment" "github_actions_dbt_airflow" {
  user = aws_iam_user.github_actions_dbt.name
  policy_arn = aws_iam_policy.github_hydra-telemetry-aws-processing_airflow[0].arn
}

# this is necessary because apparently, to update a MWAA environment, one needs to read info about subnets
resource "aws_iam_user_policy_attachment" "github_actions_dbt_vpc" {
  user = aws_iam_user.github_actions_dbt.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonVPCReadOnlyAccess"
}

resource "aws_iam_policy" "github_hydra-telemetry-aws-processing_athena" {
  name = "${terraform.workspace}-github_hydra-telemetry-aws-processing_athena"

  policy = jsonencode(
    {
      "Statement": [
          {
              "Action": [
                  "athena:Get*",
				  "athena:StartQueryExecution"
              ],
              "Effect": "Allow",
              "Resource": [
                  "*"
              ]
          },
          {
              "Action": [
                  "glue:DeleteDatabase",
                  "glue:GetDatabase",
                  "glue:GetDatabases",
                  "glue:GetTable",
                  "glue:GetTables",
                  "glue:GetPartition",
                  "glue:GetPartitions",
                  "glue:BatchGetPartition",
                  "glue:UpdateTable"
              ],
              "Effect": "Allow",
              "Resource": [
                  "*"
              ]
          },
          {
              "Action": [
                  "s3:GetBucketLocation",
                  "s3:GetObject",
                  "s3:ListBucket",
                  "s3:ListBucketMultipartUploads",
                  "s3:ListMultipartUploadParts",
                  "s3:AbortMultipartUpload",
                  "s3:CreateBucket",
                  "s3:PutObject"
              ],
              "Effect": "Allow",
              "Resource": [
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}",
                  "arn:aws:s3:::${aws_s3_bucket.telemetry.bucket}/*"
              ]
          }

      ],
      "Version": "2012-10-17"
    }
  )
}

resource "aws_iam_policy" "github_hydra-telemetry-aws-processing_airflow" {
  name = "${terraform.workspace}-github_hydra-telemetry-aws-processing_airflow"
  count = var.create_airflow_resources ? 1 : 0

  policy = jsonencode(
    {
      "Statement": [
        {
            "Action": [
                "s3:*"
            ],
            "Effect": "Allow",
            "Resource": [
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[0].bucket}",
                "arn:aws:s3:::${aws_s3_bucket.telemetry_airflow[0].bucket}/*"
            ]
        },
        {
            "Action": [
              "airflow:UpdateEnvironment",
              "airflow:GetEnvironment"
            ],
            "Effect": "Allow",
            "Resource": [
                aws_mwaa_environment.telemetry_airflow[0].arn
            ]
        }
      ],
      "Version": "2012-10-17"
    }
  )
}

