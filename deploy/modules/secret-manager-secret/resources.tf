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
  statement {
    effect = "Allow"
    principals {
      identifiers = [local.ops_role_arn]
      type        = "AWS"
    }
    actions = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.secret.arn]
  }

  dynamic "statement" {
    for_each = length(var.github_actions_role_arn) == 0 ? [] : [var.github_actions_role_arn]

    content {
      effect = "Allow"
      principals {
        identifiers = [var.github_actions_role_arn]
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
