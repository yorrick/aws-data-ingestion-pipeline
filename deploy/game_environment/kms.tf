resource "aws_kms_alias" "cloudwatch_log_group" {
  target_key_id = aws_kms_key.cloudwatch_log_group.id
  name = "alias/cloudwatch-log-group-${terraform.workspace}"
}

resource "aws_kms_key" "cloudwatch_log_group" {
  description             = "CloudWatch Log Group key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }

  policy = <<EOF
{
  "Version" : "2012-10-17",
  "Id" : "key-default-1",
  "Statement" : [ {
      "Effect" : "Allow",
      "Principal" : {
        "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      },
      "Action" : "kms:*",
      "Resource" : "*"
    },
    {
      "Effect": "Allow",
      "Principal": { "Service": "logs.${var.environment_region}.amazonaws.com" },
      "Action": [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*"
      ],
      "Resource": "*"
    }
  ]
}
EOF
}


resource "aws_kms_alias" "secrets_manager" {
  target_key_id = aws_kms_key.secrets_manager.id
  name = "alias/secrets-manager-${terraform.workspace}"
}

resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }

  policy = jsonencode(
{
  "Version" : "2012-10-17",
  "Statement" : [ {
      "Effect" : "Allow",
      "Principal" : {
        "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      },
      "Action" : "kms:*",
      "Resource" : "*"
    },
    {
      "Effect": "Allow",
      "Principal": { "Service": "secretsmanager.${var.environment_region}.amazonaws.com" },
      "Action": [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "*"
      },
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.terraform_info_secret.secret_name}-??????",
        },
        "ForAnyValue:StringLike": {
          "aws:PrincipalOrgPaths":[local.operations_ou_path]
        }
      }
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "*"
      },
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????",
        },
        "ForAnyValue:StringLike": {
          "aws:PrincipalOrgPaths":[local.operations_ou_path]
        }
      }
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "*"
      },
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????",
        },
        "ForAnyValue:StringLike": {
          "aws:PrincipalOrgPaths":[local.operations_ou_path]
        }
      }
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": data.terraform_remote_state.game_account.outputs.github_actions_role_arn
      },
      "Action": [
        "kms:*"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????",
        }
      }
    },

    {
      "Effect": "Allow",
      "Principal": {
        "AWS": data.terraform_remote_state.game_account.outputs.github_actions_role_arn
      },
      "Action": [
        "kms:*",
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????",
        }
      }
    },
    {
        "Effect": "Allow",
        "Principal": {
            "AWS": module.dbt_processing.dbt_execution_role_arn
        },
        "Action": "kms:Decrypt",
        "Resource": "*",
        "Condition": {
            "StringEquals": {
                "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
            },
            "StringLike": {
                "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
            }
        }
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::${var.analytics_account_id}:root"
      },
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
        },
        "StringLike": {
          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.analytics_info_secret.secret_name}-??????",
        }
      }
    },
  ]
}
)
}
