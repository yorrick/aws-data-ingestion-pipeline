
locals {
  product_accounts_secret_name = "product_accounts"
}

resource "aws_secretsmanager_secret" "product_accounts" {
  name = local.product_accounts_secret_name
  kms_key_id = aws_kms_alias.secrets_manager.arn
  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_secretsmanager_secret_version" "product_accounts" {
  secret_id     = aws_secretsmanager_secret.product_accounts.id
  secret_string = jsonencode(concat([
    for account in aws_organizations_organizational_unit.products_dev.accounts: {
      name = account.name
      account_id = account.id
    }
  ], [
    for account in aws_organizations_organizational_unit.products_prod.accounts: {
      name = account.name
      account_id = account.id
    }
  ]))
}

resource "aws_secretsmanager_secret_policy" "product_accounts" {
  policy     = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": local.ops_role_arn
          },
          "Action": "secretsmanager:GetSecretValue",
          "Resource": aws_secretsmanager_secret.product_accounts.arn
        }
      ]
    }
  )
  secret_arn = aws_secretsmanager_secret.product_accounts.arn
}
