resource "aws_secretsmanager_secret" "secret" {
  name = var.secret_name
  kms_key_id = var.kms_key_id
  tags = var.tags

  dynamic "replica" {
    # use dynamic block to avoid creating empty replica
    for_each = var.replica_region == null ? [] : [1]
    content {
      region = var.replica_region
    }
  }
}

# maybe this should just be done through python scripts and not through TF
resource "aws_secretsmanager_secret_version" "secret" {
  count = var.update_when_secret_changes ? 0 : 1
  secret_id     = aws_secretsmanager_secret.secret.id
  # this is managed dynamically by provisioning scripts
  secret_string = var.secret_string_init
  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret_version" "secret_that_does_not_ignore_updates" {
  count = var.update_when_secret_changes ? 1 : 0
  secret_id     = aws_secretsmanager_secret.secret.id
  # this is managed dynamically by provisioning scripts
  secret_string = var.secret_string_init
}

locals {
  secret_arn = (
    var.update_when_secret_changes ?
      aws_secretsmanager_secret_version.secret_that_does_not_ignore_updates[0].arn :
      aws_secretsmanager_secret_version.secret[0].arn
  )
}

data "aws_iam_policy_document" "secret" {
  dynamic "statement" {
    # use dynamic block to avoid creating empty statement
    for_each = length(var.read_roles) == 0 ? [] : [1]

    content {
      effect = "Allow"
      principals {
        identifiers = var.read_roles
        type        = "AWS"
      }
      actions   = ["secretsmanager:GetSecretValue"]
      resources = [local.secret_arn]
    }
  }

  dynamic "statement" {
    # use dynamic block to avoid creating empty statement
    for_each = length(var.read_ou_paths) == 0 ? [] : [1]

    content {
      effect = "Allow"
      principals {
        identifiers = ["*"]
        type        = "AWS"
      }
      actions = ["secretsmanager:GetSecretValue"]
      resources = [local.secret_arn]
      condition {
        test     = "ForAnyValue:StringLike"
        variable = "aws:PrincipalOrgPaths"
        values   = var.read_ou_paths
      }
    }
  }

  dynamic "statement" {
    # use dynamic block to avoid creating empty statement
    for_each = length(var.write_roles) == 0 ? [] : [1]

    content {
      effect = "Allow"
      principals {
        identifiers = var.write_roles
        type        = "AWS"
      }
      actions = ["secretsmanager:PutSecretValue"]
      resources = [local.secret_arn]
    }
  }
}

resource "aws_secretsmanager_secret_policy" "secret" {
  secret_arn = aws_secretsmanager_secret.secret.arn
  policy    = data.aws_iam_policy_document.secret.json
}
