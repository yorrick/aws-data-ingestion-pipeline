resource "aws_secretsmanager_secret" "secret" {
  name = var.secret_name
  kms_key_id = var.kms_key_id
  tags = var.tags
}

# maybe this should just be done through python scripts and not through TF
resource "aws_secretsmanager_secret_version" "secret" {
  secret_id     = aws_secretsmanager_secret.secret.id
  # this is managed dynamically by provisioning scripts
  secret_string = jsonencode([])
  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret_policy" "secret" {
  policy     = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Effect": "Allow",
          "Principal": {
            "AWS": var.ops_role_arn
          },
          "Action": "secretsmanager:GetSecretValue",
          "Resource": aws_secretsmanager_secret.secret.arn
        }
      ]
    }
  )
  secret_arn = aws_secretsmanager_secret.secret.arn
}
