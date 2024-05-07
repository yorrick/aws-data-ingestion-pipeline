
module "chatbot_channels" {
  source = "../modules/chatbot-channel"

  slack_channels = {
    liveops-operations-alerts = {
      channel_id   = "C055G6ANZ42"
      workspace_id = "T02H74TGF"
      sns_topic_policy = data.aws_iam_policy_document.sns_topic_policy.json
    }
    liveops-internal-alerts = {
      channel_id   = "C03G4JFPHSQ"
      workspace_id = "T02H74TGF"
      sns_topic_policy = data.aws_iam_policy_document.sns_topic_policy.json
    }
    liveops-phoenix-facing-alerts = {
      channel_id   = "C05P6E5UM4N"
      workspace_id = "T02H74TGF"
      sns_topic_policy = data.aws_iam_policy_document.sns_topic_policy.json
    }
    liveops-client-facing-alerts = {
      channel_id   = "C03EH1ZTBAS"
      workspace_id = "T02H74TGF"
      sns_topic_policy = data.aws_iam_policy_document.sns_topic_policy.json
    }
  }
}


data "aws_iam_policy_document" "sns_topic_policy" {
  statement {
    sid = "AllowSNSPublish-from-AutomationExecutionRole"

    actions = [
      "sns:Publish",
    ]

    resources = [
      "*",
    ]

    principals {
      type        = "AWS"
      identifiers = [
        "*",
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalOrgID"
      values   = [
        data.aws_organizations_organization.organization.id,
      ]
    }

    condition {
      test     = "ArnLike"
      values   = [
        "arn:aws:iam::*:role/AWS-SystemsManager-AutomationExecutionRole",
        "arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_*",
      ]
      variable = "aws:PrincipalArn"
    }
  }
}