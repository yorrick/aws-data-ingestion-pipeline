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

# TODO create a bucket to store artifacts, and allow Put|Get Object only on this bucket
resource "aws_iam_policy" "github_actions" {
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
            "Resource": [
                "${aws_s3_bucket.telemetry_artifacts.arn}",
                "${aws_s3_bucket.telemetry_artifacts.arn}/artifacts/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:UpdateFunctionCode",
                "lambda:UpdateFunctionConfiguration",
                "lambda:GetFunctionConfiguration",
                "lambda:GetFunction"
            ],
            "Resource": [
                "arn:aws:lambda:${var.region}:112254386722:function:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:PublishLayerVersion",
                "lambda:ListLayerVersions"
            ],
            "Resource": [
                "arn:aws:lambda:${var.region}:112254386722:layer:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:GetLayerVersion"
            ],
            "Resource": [
                "arn:aws:lambda:${var.region}:112254386722:layer:*:*"
            ]
        }
    ]
})
}

resource "aws_iam_user_policy_attachment" "github_actions" {
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions.arn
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

