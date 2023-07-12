resource "aws_kms_alias" "cloudwatch_log_group" {
  target_key_id = aws_kms_key.cloudwatch_log_group.id
  name = "alias/cloudwatch-log-group"
}

resource "aws_kms_key" "cloudwatch_log_group" {
  description             = "CloudWatch Log Group key"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Id" : "key-default-1",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Principal" : {
            "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          },
          "Action" : "kms:*",
          "Resource" : "*"
        },
        {
          "Effect": "Allow",
          "Principal": { "Service": "logs.${var.terraform_backend_region}.amazonaws.com" },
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
)
}


resource "aws_kms_alias" "secrets_manager" {
  target_key_id = aws_kms_key.secrets_manager.id
  name          = "alias/secrets-manager"
}

data "aws_iam_policy_document" "secrets_manager" {
  source_policy_documents = [

    data.aws_iam_policy_document.enable_iam_user_permissions.json,
    data.aws_iam_policy_document.allow_secretmanager.json,
    module.org_access_to_product_account_names.policy_document,
  ]
}

data "aws_iam_policy_document" "enable_iam_user_permissions" {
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
      identifiers = ["secretsmanager.${var.terraform_backend_region}.amazonaws.com"]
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

module "org_access_to_product_account_names" {
  source = "../modules/kms-policy-for-secrets-manager"

  actions    = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:secret:${local.product_accounts_secret_name}-??????"
  ou_path    = local.operationOUPath
}

resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key for product_accounts secret"
  deletion_window_in_days = 10
  enable_key_rotation     = true
  policy = data.aws_iam_policy_document.secrets_manager.json
}

