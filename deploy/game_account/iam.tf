resource "aws_iam_role" "aws_api_gateway_account" {
  name = "aws_api_gateway_account"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "apigateway.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "aws_api_gateway_account" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
  role       = aws_iam_role.aws_api_gateway_account.name
}

resource "aws_iam_user" "github_actions" {
  name = "github_actions"
}

resource "aws_iam_policy" "github_actions_s3" {
  name = "github_actions_s3"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:GetObject",
                "s3:ListBucket"
            ],
            # FIXME use for_each once TF allows it (https://github.com/hashicorp/terraform/issues/24476)
            "Resource": [
              "${module.ca-central-1_telemetry_artifacts.bucket_arn}",
              "${module.ca-central-1_telemetry_artifacts.bucket_arn}/artifacts/*",
              "${module.us-east-1_telemetry_artifacts.bucket_arn}",
              "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*"
            ]
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_lambda" {
  for_each = var.supported_pipeline_regions

  name = "github_actions_lambda-${each.value}"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "lambda:UpdateFunctionCode",
                "lambda:UpdateFunctionConfiguration",
                "lambda:GetFunctionConfiguration",
                "lambda:GetFunction",
                "lambda:PublishVersion",
                "lambda:UpdateAlias"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:function:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:PublishLayerVersion",
                "lambda:ListLayerVersions"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:layer:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:GetLayerVersion"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:layer:*:*"
            ]
        }
    ]
})
}

resource "aws_iam_user_policy_attachment" "github_actions_s3" {
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions_s3.arn
}

resource "aws_iam_user_policy_attachment" "github_actions_lambda" {
  for_each = var.supported_pipeline_regions
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions_lambda[each.value].arn
}


# https://docs.databricks.com/data/metastores/aws-glue-metastore.html#step-1-create-an-instance-profile-to-access-a-glue-data-catalog
resource "aws_iam_instance_profile" "ec2_glue_databricks_de_poc" {
  name = "ec2_glue_databricks_de_poc"
  path = "/"
  role = aws_iam_role.ec2_glue_databricks_de_poc.name
}

resource "aws_iam_role" "ec2_glue_databricks_de_poc" {
  name = "ec2_glue_databricks_de_poc"

  assume_role_policy = <<EOF
{
  "Version": "2008-10-17",
  "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": [
            "ec2.amazonaws.com"
          ]
        },
        "Action": [
            "sts:AssumeRole"
        ]
      }
  ]
}
EOF
}

# TODO restrict S3 access
resource "aws_iam_role_policy" "ec2_glue_databricks_de_poc" {
  name   = "ec2_glue_databricks_de_poc"
  role   = aws_iam_role.ec2_glue_databricks_de_poc.id
  policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
        "Action": [
            "s3:ListBucket",
            "s3:PutObject",
            "s3:GetObject",
            "s3:DeleteObject",
            "s3:PutObjectAcl"
        ],
        "Resource": [
            "*"
        ],
        "Effect": "Allow"
    },
    {
      "Sid": "GrantCatalogAccessToGlue",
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
        "glue:UpdateUserDefinedFunction"
      ],
      "Resource": [
        "*"
      ]
    }
  ]
}

EOF
}

