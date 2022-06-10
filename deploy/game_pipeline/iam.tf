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

# {
#  "accountEmail": "project-491730580082@storage-transfer-service.iam.gserviceaccount.com",
#  "subjectId": "117025908116781636483"
#}

resource "aws_iam_role" "gcp_data_transfer" {
  name               = "${terraform.workspace}-gcp_data_transfer"

  assume_role_policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
        "Federated": "accounts.google.com"
      },
        "Action": "sts:AssumeRoleWithWebIdentity",
        "Condition": {
          "StringEquals": {
            "accounts.google.com:sub": "project-${var.hydra_prototyping_account_number}@storage-transfer-service.iam.gserviceaccount.com",
            "accounts.google.com:aud": var.hydra_prototyping_subject_id
          }
        }
      }
    ]
})

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_role_policy_attachment" "gcp_data_transfer" {
  role       = aws_iam_role.gcp_data_transfer.name
  policy_arn = aws_iam_policy.gcp_data_transfer.arn
}

resource "aws_iam_policy" "gcp_data_transfer" {
  name = "${terraform.workspace}-gcp_data_transfer"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:Get*",
                "s3:List*",
                "s3:Delete*"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}",
                "${aws_s3_bucket.telemetry.arn}/${var.output_prefix}/*"
            ]
        }
    ]
}
)

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_policy" "bigquery_omni_connection" {
  name = "${terraform.workspace}-bigquery_omni_connection"

  policy = jsonencode({
      "Version": "2012-10-17",
      "Statement": [
          {
            "Effect": "Allow",
            "Action": [
                "s3:Get*",
                "s3:List*",
                "s3:Delete*"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry.arn}",
                "${aws_s3_bucket.telemetry.arn}/${var.output_prefix}/*"
            ]
          }
      ]
    })
}

resource "aws_iam_role" "bigquery_omni_connection" {
    name = "${terraform.workspace}-bigquery_omni_connection"
    max_session_duration = 43200

    assume_role_policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "Federated": "accounts.google.com"
          },
          "Action": "sts:AssumeRoleWithWebIdentity",
          "Condition": {
            "StringEquals": {
              "accounts.google.com:sub": var.big_query_google_identity
            }
          }
        }
      ]
    })
}

resource "aws_iam_role_policy_attachment" "bigquery_omni_connection" {
  role       = aws_iam_role.bigquery_omni_connection.name
  policy_arn = aws_iam_policy.bigquery_omni_connection.arn
}

resource "aws_iam_openid_connect_provider" "bigquery_omni_connection" {
  url = "https://accounts.google.com"

  client_id_list = [
    var.big_query_google_identity
  ]

  thumbprint_list = []
}
