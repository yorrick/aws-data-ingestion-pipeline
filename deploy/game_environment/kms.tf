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

data "aws_iam_policy_document" "secrets_manager" {
  source_policy_documents = [
    data.aws_iam_policy_document.allow_current_account.json,
    data.aws_iam_policy_document.allow_secretmanager.json,
    data.aws_iam_policy_document.terraform_info_secret.json,
    data.aws_iam_policy_document.ingest_api_app_secret.json,
    data.aws_iam_policy_document.processing_app_secret.json,
    data.aws_iam_policy_document.analytics_info_secret.json,
    data.aws_iam_policy_document.dbt_processing_app_secret.json,
  ]
}

data "aws_iam_policy_document" "allow_current_account" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
      type        = "AWS"
    }
    actions = [
      "kms:*",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "allow_secretmanager" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["secretsmanager.${var.environment_region}.amazonaws.com"]
      type        = "Service"
    }
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]
  }
}

# TODO make this a module
data "aws_iam_policy_document" "terraform_info_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["*"]
      type        = "AWS"
    }
    actions = [
      "kms:Decrypt",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = [
        "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.terraform_info_secret.secret_name}-??????"
      ]
      variable = "kms:EncryptionContext:SecretARN"
    }
    condition {
      test     = "ForAnyValue:StringLike"
      variable = "aws:PrincipalOrgPaths"
      values   = [local.operations_ou_path]
    }
  }
}

data "aws_iam_policy_document" "ingest_api_app_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["*"]
      type        = "AWS"
    }
    actions = [
      "kms:Decrypt",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = ["arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????"]
      variable = "kms:EncryptionContext:SecretARN"
    }
    condition {
      test     = "ForAnyValue:StringLike"
      values   = [local.operations_ou_path]
      variable = "aws:PrincipalOrgPaths"
    }
  }
}

data "aws_iam_policy_document" "processing_app_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["*"]
      type        = "AWS"
    }
    actions = [
      "kms:Decrypt",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = ["arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"]
      variable = "kms:EncryptionContext:SecretARN"
    }
    condition {
      test     = "ForAnyValue:StringLike"
      values   = [local.operations_ou_path]
      variable = "aws:PrincipalOrgPaths"
    }
  }
}

data "aws_iam_policy_document" "analytics_info_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = ["*"]
      type        = "AWS"
    }
    actions = [
      "kms:Decrypt",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = ["arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.analytics_info_secret.secret_name}-??????"]
      variable = "kms:EncryptionContext:SecretARN"
    }
    condition {
      test     = "ForAnyValue:StringLike"
      values   = [local.operations_ou_path]
      variable = "aws:PrincipalOrgPaths"
    }
  }
}

data "aws_iam_policy_document" "github_action_ingest_api_app_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]
      type        = "AWS"
    }
    actions = [
      "kms:*",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = [
        "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????"
      ]
      variable = "kms:EncryptionContext:SecretARN"
    }
  }
}

data "aws_iam_policy_document" "github_action_processing_app_secret" {
  statement {
    effect = "Allow"
    principals {
      identifiers = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]
      type        = "AWS"
    }
    actions = [
      "kms:*",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = [
        "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
      ]
      variable = "kms:EncryptionContext:SecretARN"
    }
  }
}

data "aws_iam_policy_document" "dbt_processing_app_secret" {
  dynamic "statement" {
    for_each = var.create_ecs_resources ? [[module.dbt_processing.dbt_execution_role_arn]] : []

    content {
      effect = "Allow"
      principals {
          identifiers = statement.value
          type        = "AWS"
      }
      actions = [
          "kms:Decrypt",
      ]
      resources = ["*"]
      condition {
        test     = "StringEquals"
        values   = ["secretsmanager.${var.environment_region}.amazonaws.com"]
        variable = "kms:ViaService"
      }
      condition {
        test     = "StringLike"
        values   = ["arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"]
        variable = "kms:EncryptionContext:SecretARN"
      }
    }
  }
}


resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }

  policy = data.aws_iam_policy_document.secrets_manager.json

#  policy = jsonencode(
#{
#  "Version" : "2012-10-17",
#  "Statement" : [
#    {
#      "Effect" : "Allow",
#      "Principal" : {
#        "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
#      },
#      "Action" : "kms:*",
#      "Resource" : "*"
#    },
#    {
#      "Effect": "Allow",
#      "Principal": { "Service": "secretsmanager.${var.environment_region}.amazonaws.com" },
#      "Action": [
#        "kms:Encrypt*",
#        "kms:Decrypt*",
#        "kms:ReEncrypt*",
#        "kms:GenerateDataKey*",
#        "kms:Describe*"
#      ],
#      "Resource": "*"
#    },
#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": "*"
#      },
#      "Action": [
#        "kms:Decrypt"
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.terraform_info_secret.secret_name}-??????",
#        },
#        "ForAnyValue:StringLike": {
#          "aws:PrincipalOrgPaths":[local.operations_ou_path]
#        }
#      }
#    },
#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": "*"
#      },
#      "Action": [
#        "kms:Decrypt"
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????",
#        },
#        "ForAnyValue:StringLike": {
#          "aws:PrincipalOrgPaths":[local.operations_ou_path]
#        }
#      }
#    },
#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": "*"
#      },
#      "Action": [
#        "kms:Decrypt"
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????",
#        },
#        "ForAnyValue:StringLike": {
#          "aws:PrincipalOrgPaths":[local.operations_ou_path]
#        }
#      }
#    },
#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": data.terraform_remote_state.game_account.outputs.github_actions_role_arn
#      },
#      "Action": [
#        "kms:*"
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.ingest_api_app_secret.secret_name}-??????",
#        }
#      }
#    },

#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": data.terraform_remote_state.game_account.outputs.github_actions_role_arn
#      },
#      "Action": [
#        "kms:*",
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????",
#        }
#      }
#    },
#    {
#        "Effect": "Allow",
#        "Principal": {
##          TODO conditional block
#            "AWS": module.dbt_processing.dbt_execution_role_arn
#        },
#        "Action": "kms:Decrypt",
#        "Resource": "*",
#        "Condition": {
#            "StringEquals": {
#                "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#            },
#            "StringLike": {
#                "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.processing_app_secret.secret_name}-??????"
#            }
#        }
#    },
#    {
#      "Effect": "Allow",
#      "Principal": {
#        "AWS": "arn:aws:iam::${var.analytics_account_id}:root"
#      },
#      "Action": [
#        "kms:Decrypt"
#      ],
#      "Resource": "*",
#      "Condition": {
#        "StringEquals": {
#          "kms:ViaService": "secretsmanager.${var.environment_region}.amazonaws.com"
#        },
#        "StringLike": {
#          "kms:EncryptionContext:SecretARN": "arn:aws:secretsmanager:${var.environment_region}:${data.aws_caller_identity.current.account_id}:secret:${module.analytics_info_secret.secret_name}-??????",
#        }
#      }
#    },
#  ]
#}
#)
}
