
resource "aws_iam_role" "aws_api_gateway_account" {
  name = var.api_gateway_role_name

  assume_role_policy = jsonencode(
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
)

  tags = {
    # used by SCP to identify who can have access to log groups flagged as "contains-pii = true"
    access-pii = true
  }
}

resource "aws_iam_role_policy_attachment" "aws_api_gateway_account" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
  role       = aws_iam_role.aws_api_gateway_account.name
}

# https://github.com/aws-actions/configure-aws-credentials/issues/357
# https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc_verify-thumbprint.html
data "tls_certificate" "github" {
  url = "https://token.actions.githubusercontent.com/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com",
  ]

  # https://github.blog/changelog/2022-01-13-github-actions-update-on-oidc-based-deployments-to-aws/
  # https://github.blog/changelog/2023-06-27-github-actions-update-on-oidc-integration-with-aws/
  thumbprint_list = toset(concat(
    data.tls_certificate.github.certificates.*.sha1_fingerprint,
    [
      "6938fd4d98bab03faadb97b34396831e3780aea1",
      "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
    ]
  ))
}

resource "aws_iam_role" "github_actions" {
  name = "github_actions"

  assume_role_policy = jsonencode(
  {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Effect": "Allow",
              "Principal": {
                  "Federated": aws_iam_openid_connect_provider.github.arn
              },
              "Action": "sts:AssumeRoleWithWebIdentity",
              "Condition": {
                  "StringLike": {
                      "${aws_iam_openid_connect_provider.github.url}:sub": "repo:PhoenixLabsCanada/hydra-telemetry-aws-ingest:*"
                  },
                  "ForAllValues:StringEquals": {
                      "${aws_iam_openid_connect_provider.github.url}:aud": "sts.amazonaws.com",
                      "${aws_iam_openid_connect_provider.github.url}:iss": "http://${aws_iam_openid_connect_provider.github.url}"
                  }
              }
          },
          {
              "Effect": "Allow",
              "Principal": {
                  "Federated": aws_iam_openid_connect_provider.github.arn
              },
              "Action": "sts:AssumeRoleWithWebIdentity",
              "Condition": {
                  "StringLike": {
                      "${aws_iam_openid_connect_provider.github.url}:sub": "repo:PhoenixLabsCanada/hydra-telemetry-aws-processing:*"
                  },
                  "ForAllValues:StringEquals": {
                      "${aws_iam_openid_connect_provider.github.url}:aud": "sts.amazonaws.com",
                      "${aws_iam_openid_connect_provider.github.url}:iss": "http://${aws_iam_openid_connect_provider.github.url}"
                  }
              }
          },
          {
              "Effect": "Allow",
              "Principal": {
                  "Federated": aws_iam_openid_connect_provider.github.arn
              },
              "Action": "sts:AssumeRoleWithWebIdentity",
              "Condition": {
                  "StringLike": {
                      "${aws_iam_openid_connect_provider.github.url}:sub": "repo:PhoenixLabsCanada/hydra-telemetry-external-integrations:*"
                  },
                  "ForAllValues:StringEquals": {
                      "${aws_iam_openid_connect_provider.github.url}:aud": "sts.amazonaws.com",
                      "${aws_iam_openid_connect_provider.github.url}:iss": "http://${aws_iam_openid_connect_provider.github.url}"
                  }
              }
          }
      ]
  }
  )
}

resource "aws_iam_role_policy_attachment" "github_actions_ecr" {
  role = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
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
            "Resource": flatten([
              for region in var.supported_environment_regions : [
                "arn:aws:s3:::${var.artifacts_bucket_prefix}.${region}",
                "arn:aws:s3:::${var.artifacts_bucket_prefix}.${region}/artifacts/*",
              ]
            ])
        },
        {
          "Effect": "Allow",
          "Action": [
            "kms:Encrypt*",
            "kms:ReEncrypt*",
            "kms:GenerateDataKey*",
          ],
          "Resource": flatten([
              for region in var.supported_environment_regions : [
                "arn:aws:kms:${region}:${var.ops_account_id}:key/*",
              ]
            ])
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_kms_access_for_s3_artifacts" {
  name = "github_actions_kms_access_for_s3_artifacts"

  policy = jsonencode({
    "Version": "2012-10-17",
    "Statement": [
      {
        "Action": [
          "kms:Decrypt"
        ],
        "Effect": "Allow",
        "Resource": [
          for region in var.supported_environment_regions : "arn:aws:kms:${region}:${var.ops_account_id}:key/*"
        ]
      }
    ]
  })
}

resource "aws_iam_policy" "github_actions_api_gateway" {
  name = "github_actions_api_gateway"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "apigateway:GET",
            "Resource": "*"
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_lambda" {
  for_each = var.supported_environment_regions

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
              # Lambda layers are stored in ops account artifacts bucket
              "arn:aws:lambda:${each.value}:${var.ops_account_id}:layer:*:*",
              var.lambda_insights_layer_arn,
              var.lambda_appconfig_layer_arn,
            ]
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_athena_glue_access" {
  name = "github_actions_athena_glue_access"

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
              "glue:*",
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
            ],
            "Resource": [
                "arn:aws:s3:::*-phxlabs-telemetry/*",
                "arn:aws:s3:::*-phxlabs-telemetry",
            ],
        },
        {
           "Effect": "Allow",
            "Action": [
                "s3:AbortMultipartUpload",
                "s3:PutObject",
                "s3:DeleteObject*"
            ],
            "Resource": [
                "arn:aws:s3:::*-phxlabs-telemetry/${var.athena_result_prefix}/*",
            ],
        }
    ]
}
)
}

resource "aws_iam_policy" "github_actions_airflow_access" {
  name = "github_actions_airflow_access"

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
                "arn:aws:s3:::*airflow*-phxlabs-telemetry",
                "arn:aws:s3:::*airflow*-phxlabs-telemetry/*"
            ]
        },
    ]
}
)
}

resource "aws_iam_policy" "github_actions_ssm" {
  name = "github_actions_ssm"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ssm:DescribeParameters"
            ],
            "Resource": "*"
        },
        {
            "Action": [
              "ssm:GetParameter*",
            ],
            "Effect": "Allow",
            "Resource": ["*"]
        }
    ]
}
)
}

resource "aws_iam_policy" "github_actions_code_artifact" {
  name = "github_actions_code_artifact"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "codeartifact:GetAuthorizationToken",
                "codeartifact:GetRepositoryEndpoint",
                "codeartifact:ReadFromRepository",
            ],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "sts:GetServiceBearerToken",
            ],
            "Resource": "*"
        }
    ]
})
}

resource "aws_iam_role_policy_attachment" "github_actions_s3" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_s3.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_kms" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_kms_access_for_s3_artifacts.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_api_gateway" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_api_gateway.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_lambda" {
  for_each = var.supported_environment_regions
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_lambda[each.value].arn
}

resource "aws_iam_role_policy_attachment" "github_actions_athena_glue_access" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_athena_glue_access.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_airflow_access" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_airflow_access.arn
}

# this is necessary because apparently, to update a MWAA environment, one needs to read info about subnets
resource "aws_iam_role_policy_attachment" "github_actions_vpc" {
  role = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonVPCReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "github_actions_ssm" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_ssm.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_code_artifact" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_code_artifact.arn
}





resource "aws_iam_policy" "athena" {
  name   = var.athena_policy_name
  path   = "/"
  policy = data.aws_iam_policy_document.athena.json
}

data "aws_iam_policy_document" "athena" {
  statement {
    actions = [
      "athena:*"
    ]
    effect    = "Allow"
    resources = ["*"]
  }

  statement {
    actions = [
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
    ]
    effect   = "Allow"
    resources = ["*"]
  }

  statement {
    actions = [
      "s3:GetBucketLocation",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:ListBucketMultipartUploads",
      "s3:ListMultipartUploadParts",
      "s3:AbortMultipartUpload",
      "s3:CreateBucket",
      "s3:PutObject"
    ]
    effect   = "Allow"
    resources = [
      "arn:aws:s3:::*",
      "arn:aws:s3:::*/*",
    ]
  }
}



resource "aws_iam_policy" "sqlworkbench" {
  name   = var.sqlworkbench_policy_name
  path   = "/"
  policy = data.aws_iam_policy_document.sqlworkbench.json
}

data "aws_iam_policy_document" "sqlworkbench" {
  statement {
    actions = [
      "sqlworkbench:*"
    ]
    effect    = "Allow"
    resources = ["*"]
  }
}
