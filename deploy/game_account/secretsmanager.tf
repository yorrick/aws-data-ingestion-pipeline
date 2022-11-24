
locals {
  environment_names_secret_name = "/environments"
}

resource "aws_secretsmanager_secret" "environment_names" {
  name = local.environment_names_secret_name
  kms_key_id = aws_kms_alias.secrets_manager.arn
  tags = {
    tf_workspace = terraform.workspace
    type = "environment"
  }
}

resource "aws_secretsmanager_secret_version" "environment_names" {
  secret_id     = aws_secretsmanager_secret.environment_names.id
  # this is managed dynamically by provisioning scripts
  secret_string = jsonencode([])
  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret_policy" "environment_names" {
  policy     = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": local.ops_role_arn
          },
          "Action": [
            "secretsmanager:GetSecretValue",
            "secretsmanager:ListSecrets",
          ],
          "Resource": aws_secretsmanager_secret.environment_names.arn
        }
      ]
    }
  )
  secret_arn = aws_secretsmanager_secret.environment_names.arn
}
