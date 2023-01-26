resource "aws_secretsmanager_secret" "secret" {
  name = var.secret_name
  kms_key_id = var.kms_key_id
  tags = var.tags
}

# maybe this should just be done through python scripts and not through TF
resource "aws_secretsmanager_secret_version" "secret" {
  secret_id     = aws_secretsmanager_secret.secret.id
  # this is managed dynamically by provisioning scripts
  secret_string = jsonencode({})
  lifecycle {
    ignore_changes = [secret_string]
  }
}

data "aws_iam_policy_document" "secret" {
  dynamic "statement" {
    for_each = length(var.read_roles) == 0 ? [] : [var.read_roles]

    content {
      effect = "Allow"
      principals {
        identifiers = var.read_roles
        type        = "AWS"
      }
      actions = ["secretsmanager:GetSecretValue"]
      resources = [aws_secretsmanager_secret.secret.arn]
    }
  }

  dynamic "statement" {
    for_each = length(var.write_roles) == 0 ? [] : [var.write_roles]

    content {
      effect = "Allow"
      principals {
        identifiers = var.write_roles
        type        = "AWS"
      }
      actions = ["secretsmanager:PutSecretValue"]
      resources = [aws_secretsmanager_secret.secret.arn]
    }
  }
}

resource "aws_secretsmanager_secret_policy" "secret" {
  secret_arn = aws_secretsmanager_secret.secret.arn
  policy    = data.aws_iam_policy_document.secret.json
}
