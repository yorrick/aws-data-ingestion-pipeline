data "aws_caller_identity" "current" {}

resource "aws_sns_topic" "default" {
  name         = var.topic_name
  display_name = var.topic_name
}

resource "aws_sns_topic_policy" "default" {
  arn = aws_sns_topic.default.arn
  policy = data.aws_iam_policy_document.default.json
}


data "aws_iam_policy_document" "default" {
  source_policy_documents = concat(
    [data.aws_iam_policy_document.all_publish_alarms.json],
    var.topic_policy == "" ? [] : [var.topic_policy]
  )
}

data "aws_iam_policy_document" "all_publish_alarms" {
  policy_id = "${var.topic_name}_Allow_Publish_Alarms"

  statement {
    actions = [
      "sns:GetTopicAttributes",
      "sns:SetTopicAttributes",
      "sns:AddPermission",
      "sns:RemovePermission",
      "sns:DeleteTopic",
      "sns:Subscribe",
      "sns:ListSubscriptionsByTopic",
      "sns:Publish"
    ]
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      values   = [data.aws_caller_identity.current.account_id]
      variable = "AWS:SourceOwner"
    }

    resources = [
      aws_sns_topic.default.arn,
    ]
  }
}
