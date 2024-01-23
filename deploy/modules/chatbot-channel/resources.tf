resource "awscc_chatbot_slack_channel_configuration" "slack_channel_configuration" {
  for_each = var.slack_channels

  configuration_name = each.key
  slack_channel_id = each.value.channel_id
  slack_workspace_id = each.value.workspace_id

  sns_topic_arns = [
    module.sns_topic[each.key].topic_arn
  ]
  iam_role_arn = aws_iam_role.chatbot_role.arn

  logging_level = "INFO"
  guardrail_policies = [
    data.aws_iam_policy.ReadOnlyAccess.arn,
    data.aws_iam_policy.AWSIncidentManagerResolverAccess.arn,
  ]
}

module "sns_topic" {
  for_each = var.slack_channels

  source     = "../../modules/sns-alarm-topic"
  topic_name = each.key

  topic_policy = each.value.sns_topic_policy
}

data "aws_iam_policy" "ReadOnlyAccess" {
  name = "ReadOnlyAccess"
}

data "aws_iam_policy" "AWSIncidentManagerResolverAccess" {
  name = "AWSIncidentManagerResolverAccess"
}

resource "aws_iam_role" "chatbot_role" {
  name               = "chatbot_role"
  assume_role_policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Action" : "sts:AssumeRole",
          "Principal" : {
            "Service" : "chatbot.amazonaws.com"
          },
          "Effect" : "Allow",
        }
      ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "chatbot_role_policy_attachment" {
  role       = aws_iam_role.chatbot_role.name
  policy_arn = aws_iam_policy.chatbot_policy.arn
}

resource "aws_iam_role_policy_attachment" "chatbot_role_policy_attachment_AWSIncidentManagerResolverAccess" {
  role       = aws_iam_role.chatbot_role.name
  policy_arn = data.aws_iam_policy.AWSIncidentManagerResolverAccess.arn
}

resource "aws_iam_policy" "chatbot_policy" {
  name        = "chatbot_policy"
  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Action": [
                  "cloudwatch:Describe*",
                  "cloudwatch:Get*",
                  "cloudwatch:List*"
              ],
              "Effect": "Allow",
              "Resource": "*"
          }
      ]
    }
  )
}
