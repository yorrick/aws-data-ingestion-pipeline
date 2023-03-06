resource "aws_kms_alias" "secrets_manager" {
  target_key_id = aws_kms_key.secrets_manager.id
  name = "alias/secrets-manager-${terraform.workspace}"
}

data "aws_iam_policy_document" "secrets_manager" {
  source_policy_documents = [
      data.aws_iam_policy_document.allow_current_account.json,
      data.aws_iam_policy_document.allow_secretmanager.json,
      module.org_access_to_product_account_names.policy_document,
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

  actions = ["kms:Decrypt"]
  secret_arn = "arn:aws:secretsmanager:${var.terraform_backend_region}:${data.aws_caller_identity.current.account_id}:secret:${local.product_accounts_secret_name}-??????"
  ou_path = local.operationOUPath
}



resource "aws_kms_key" "secrets_manager" {
  description             = "Secrets Manager key (${terraform.workspace})"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = {
    tf_workspace = terraform.workspace
  }
  policy = data.aws_iam_policy_document.secrets_manager.json
}
