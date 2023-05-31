locals {
  control_tower_key_alias_name = "alias/control_tower"
}

# this key is used by control tower landing zone
resource "aws_kms_alias" "control_tower" {
  target_key_id = aws_kms_key.control_tower.id
  name          = local.control_tower_key_alias_name
}

resource "aws_kms_key" "control_tower" {
  description             = "Control Tower key"
  deletion_window_in_days = 10
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.control_tower_kms_key.json
}

data "aws_iam_policy_document" "control_tower_kms_key" {
  statement {
    effect = "Allow"
    principals {
      identifiers = [
        "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      ]
      type        = "AWS"
    }
    actions = [
      "kms:*",
    ]
    resources = ["*"]
  }

  statement {
    effect = "Allow"
    principals {
      identifiers = ["config.amazonaws.com"]
      type        = "Service"
    }
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
    ]
    resources = ["arn:aws:kms:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:*"]
  }

  statement {
    effect = "Allow"
    principals {
      identifiers = ["cloudtrail.amazonaws.com"]
      type        = "Service"
    }
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
    ]
    resources = ["arn:aws:kms:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:*"]

    condition {
      test     = "StringEquals"
      values   = ["arn:aws:cloudtrail:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:trail/aws-controltower-BaselineCloudTrail"]
      variable = "aws:SourceArn"
    }

    condition {
      test     = "StringLike"
      values   = ["arn:aws:cloudtrail:*:${data.aws_caller_identity.current.account_id}:trail/*"]
      variable = "kms:EncryptionContext:aws:cloudtrail:arn"
    }
  }
}
