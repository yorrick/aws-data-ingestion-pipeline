variable "principals_identifiers" {
  type        = list(string)
  description = "Principal identifiers"
  default     = ["*"]
}

data "aws_iam_policy_document" "document" {
  statement {
    effect = "Allow"
    principals {
      identifiers = var.principals_identifiers
      type        = "AWS"
    }
    actions = var.actions
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["secretsmanager.${local.region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      values   = [var.secret_arn]
      variable = "kms:EncryptionContext:SecretARN"
    }

    dynamic "condition" {
      for_each = var.ou_path == "" ? [] : [[var.ou_path]]
      content {
        test     = "ForAnyValue:StringLike"
        values   = condition.value
        variable = "aws:PrincipalOrgPaths"
      }
    }
  }
}
