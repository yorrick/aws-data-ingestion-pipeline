
locals {
  app_versions_cloudwatch_widget_role_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/app_versions_cloudwatch_widget"
}



resource "aws_iam_role" "app_versions_cloudwatch_widget" {
  name               = "app_versions_cloudwatch_widget"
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
      "Action": "sts:AssumeRole",
      # avoid confused deputy problem https://docs.aws.amazon.com/IAM/latest/UserGuide/confused-deputy.html, "Cross-service confused deputy prevention"
      "Condition": {
        "ArnLike": {
          "aws:SourceArn": aws_lambda_function.app_versions_cloudwatch_widget.arn
        }
      }
    }
  ]
}
)
}

resource "aws_iam_role_policy_attachment" "app_versions_cloudwatch_widget" {
  policy_arn = aws_iam_policy.app_versions_cloudwatch_widget.arn
  role       = aws_iam_role.app_versions_cloudwatch_widget.name
}

resource "aws_iam_policy" "app_versions_cloudwatch_widget" {
  name = "app_versions_cloudwatch_widget"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "logs:CreateLogGroup",
            "Resource": "arn:aws:logs:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "logs:CreateLogStream",
                "logs:PutLogEvents"
            ],
            "Resource": [
                "arn:aws:logs:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${local.app_versions_cloudwatch_widget_function_name}:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "ssm:*"
            ],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "ssm:GetParameters",
                "ssm:GetParameter"
            ],
            "Resource": "arn:aws:ssm:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:parameter/*"
        },
        {
          "Effect": "Allow",
          "Action": "sts:AssumeRole",
          "Resource": "arn:aws:iam::*:role/*-app_versions"
        }
    ]
}
)
}

resource "aws_iam_role_policy_attachment" "app_versions_cloudwatch_widget_secrets_manager" {
  policy_arn = aws_iam_policy.secrets_manager.arn
  role       = aws_iam_role.app_versions_cloudwatch_widget.name
}


resource "aws_iam_policy" "secrets_manager" {
  name = "secrets_manager"

  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Action": [
            "secretsmanager:GetSecretValue"
          ],
          "Resource": [
            "${var.product_accounts_terraform_info_secret_arn}-??????",
            "${var.product_accounts_ingest_app_info_secret_arn}-??????",
            "${var.product_accounts_processing_app_info_secret_arn}-??????",
            "${aws_secretsmanager_secret_version.product_accounts.arn}-??????",
            "${local.product_accounts_environments_secret_arn}-??????"
          ]
        },
        {
          "Effect": "Allow",
          "Action": [
            "kms:Decrypt"
          ],
          "Resource": [
            "arn:aws:kms:*:*:key/*"
          ]
        }
      ]
    }
  )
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
          },
          {
                "Effect": "Allow",
                "Principal": {
                    "Federated": aws_iam_openid_connect_provider.github.arn
                },
                "Action": "sts:AssumeRoleWithWebIdentity",
                "Condition": {
                    "StringLike": {
                        "${aws_iam_openid_connect_provider.github.url}:sub": "repo:PhoenixLabsCanada/liveops-financials-pipelines:*"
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
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_sts" {
  name = "github_actions_sts"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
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

resource "aws_iam_policy" "github_actions_ecr" {
  name = "github_actions_ecr"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ecr:GetAuthorizationToken"
            ],
            "Resource": "*"
        },
        {
          "Effect": "Allow",
          "Action": [
            "ecr:BatchGetImage",
            "ecr:GetDownloadUrlForLayer"
          ],
          "Resource": aws_ecr_repository.ingest_app_packaging.arn
        },
        {
          "Effect" : "Allow",
          "Action" : [
            "ecr:CompleteLayerUpload",
            "ecr:UploadLayerPart",
            "ecr:InitiateLayerUpload",
            "ecr:BatchCheckLayerAvailability",
            "ecr:PutImage"
          ],
          "Resource": aws_ecr_repository.financials_pipelines.arn
        }

    ]
})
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
            "Resource": [
              module.us-east-1_telemetry_artifacts.bucket_arn,
              "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*"
            ]
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_lambda" {
  name = "github_actions_lambda"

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
            ],
            "Resource": [
                "arn:aws:lambda:us-east-1:${data.aws_caller_identity.current.account_id}:function:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:PublishLayerVersion",
                "lambda:ListLayerVersions",
            ],
            "Resource": [
                "arn:aws:lambda:us-east-1:${data.aws_caller_identity.current.account_id}:layer:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:GetLayerVersion",
                "lambda:AddLayerVersionPermission",
            ],
            "Resource": [
                "arn:aws:lambda:us-east-1:${data.aws_caller_identity.current.account_id}:layer:*:*"
            ]
        }
    ]
})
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
              "ssm:GetParameter",
            ],
            "Effect": "Allow",
            "Resource": ["*"]
        }
    ]
}
)
}

resource "aws_iam_role_policy_attachment" "github_actions_code_artifact" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_code_artifact.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_sts" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_sts.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_ecr" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_ecr.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_s3" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_s3.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_lambda" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_lambda.arn
}

resource "aws_iam_role_policy_attachment" "github_actions_ssm" {
  role = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions_ssm.arn
}

resource "aws_iam_instance_profile" "ssm" {
  name = "ssm"
  role = aws_iam_role.ssm.name
}

resource "aws_iam_role" "ssm" {
  assume_role_policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "Service": "ec2.amazonaws.com"
          },
          "Action": "sts:AssumeRole"
        }
      ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "ssm_s3" {
  role = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "ssm_cloudwatch" {
  role = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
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

# inspired of https://docs.aws.amazon.com/incident-manager/latest/userguide/incident-manager-cross-account-cross-region.html
# From https://support.console.aws.amazon.com/support/home?region=us-east-1#/case/?displayId=170127644301569&language=en
# With Incident Manager it switches back and forth between both, based on the following scenarios.
#
#- To Start the Automation the RunBook Role is Required.
#- If you do not Specify the AutomationAssumeRole, The automation will assume the RunBook Role to execute all the actions on the document. If the RunBook Role does not the required permissions to execute the actions in the document, the RunBook Role will try to Pass-role to the Role specified on the policy, and if that role is not found then the automation fails.
resource "aws_iam_role" "automation_administration" {
  name = "AWS-SystemsManager-AutomationAdministrationRole"
  assume_role_policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Principal": {
                    "Service": "ssm.amazonaws.com"
                },
                "Action": "sts:AssumeRole",
                "Condition": {
                    "StringEquals": {
                        "aws:SourceAccount": data.aws_caller_identity.current.account_id
                    },
                    "ArnLike": {
                        "aws:SourceArn": "arn:aws:ssm:*:${data.aws_caller_identity.current.account_id}:automation-execution/*"
                    }
                }
            }
        ]
    }
  )
}

resource "aws_iam_role_policy" "automation_administration" {
  name = "AssumeRole-AWSSystemsManagerAutomationExecutionRole"
  role = aws_iam_role.automation_administration.name
  policy = data.aws_iam_policy_document.automation_administration.json
}

locals {
  automation_execution_role_name = "AWS-SystemsManager-AutomationExecutionRole"
}

data "aws_iam_policy_document" "automation_administration" {
  statement {
    actions = [
      "sts:AssumeRole"
    ]
    effect    = "Allow"
    resources = [
#      "arn:aws:iam::*:role/${local.automation_execution_role_name}-data-loss"
      "arn:aws:iam::*:role/${local.automation_execution_role_name}"
    ]
  }

  statement {
    actions = [
      "organizations:ListAccountsForParent"
    ]
    effect    = "Allow"
    resources = ["*"]
  }
}

# inspired of https://docs.aws.amazon.com/incident-manager/latest/userguide/incident-manager-cross-account-cross-region.html
resource "aws_iam_role" "automation_administration_read_only" {
  name = "AWS-SystemsManager-AutomationReadOnlyAdministrationRole"
  assume_role_policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Effect": "Allow",
                "Principal": {
                    "Service": "ssm.amazonaws.com"
                },
                "Action": "sts:AssumeRole",
            }
        ]
    }
  )
}

resource "aws_iam_role_policy" "automation_administration_read_only" {
  name = "AssumeRole-AWSSystemsManagerAutomationReadOnlyRole"
  role = aws_iam_role.automation_administration_read_only.name
  policy = data.aws_iam_policy_document.automation_administration_read_only.json
}

data "aws_iam_policy_document" "automation_administration_read_only" {
  statement {
    actions = [
      "sts:AssumeRole"
    ]
    effect    = "Allow"
    resources = [
      "arn:aws:iam::*:role/AWS-SystemsManager-AutomationReadOnlyRole"
    ]
  }

  statement {
    actions = [
      "organizations:ListAccountsForParent"
    ]
    effect    = "Allow"
    resources = ["*"]
  }
}
