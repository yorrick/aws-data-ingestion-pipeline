module "slack_notifications" {
  source = "../modules/chatbot-channel"

  slack_channels = {
    liveops-aws-operations = {
      channel_id   = "C055G6ANZ42"
      workspace_id = "T02H74TGF"
      sns_topic_policy = data.aws_iam_policy_document.liveops-aws-operations_sns_topic_policy.json
    }
  }
}

data "aws_iam_policy_document" "liveops-aws-operations_sns_topic_policy" {
  policy_id = "liveops-aws-operations-sns_topic_policy"

  statement {
    sid       = "liveops-aws-operations-sns_topic_policy_trust-budgets-to-publish"
    effect    = "Allow"
    actions   = [
        "sns:GetTopicAttributes",
        "sns:SetTopicAttributes",
        "sns:AddPermission",
        "sns:RemovePermission",
        "sns:DeleteTopic",
        "sns:Subscribe",
        "sns:ListSubscriptionsByTopic",
        "sns:Publish"
    ]
    resources = ["arn:aws:sns:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:liveops-aws-operations"]

    principals {
      type        = "Service"
      identifiers = ["budgets.amazonaws.com"]
    }
  }
}
