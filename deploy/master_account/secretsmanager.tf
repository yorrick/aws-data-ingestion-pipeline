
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
    for account in aws_organizations_organizational_unit.liveops_facing_products.accounts: {
      name = account.name
      account_id = account.id
    }
  ], [
    for account in aws_organizations_organizational_unit.phoenix_facing_products.accounts: {
      name = account.name
      account_id = account.id
    }
  ], [
    for account in aws_organizations_organizational_unit.client_facing_products.accounts: {
      name = account.name
      account_id = account.id
    }
  ]))
}

locals {
  # OU ids are not globally unique, so we need to include the org id
  # see https://aws.amazon.com/blogs/security/iam-share-aws-resources-groups-aws-accounts-aws-organizations/
  # org-id/root-id/ou-id/....
  # This path also include children OUs
  operationOUPath = "${data.aws_organizations_organization.org.id}/*/${aws_organizations_organizational_unit.operations.id}/*"
}

resource "aws_secretsmanager_secret_policy" "product_accounts" {
  policy     = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": "*"
          },
          "Action": "secretsmanager:GetSecretValue",
          "Resource": aws_secretsmanager_secret.product_accounts.arn
          "Condition":{
            "ForAnyValue:StringLike": {
              "aws:PrincipalOrgPaths":[local.operationOUPath]
            }
          }
        }
      ]
    }
  )
  secret_arn = aws_secretsmanager_secret.product_accounts.arn
}
