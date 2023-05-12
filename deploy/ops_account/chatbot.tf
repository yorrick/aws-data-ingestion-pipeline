
#TODO use chatbot module for all channels (some are not defined in TF)!

resource "awscc_chatbot_slack_channel_configuration" "security_notifications" {
  configuration_name = "security_notifications"
  slack_channel_id = var.slack_channels["liveops_security_alerts"].channel_id
  slack_workspace_id = var.slack_channels["liveops_security_alerts"].workspace_id

  sns_topic_arns = [
    module.security_notifications.topic_arn
  ]
  iam_role_arn = aws_iam_role.chatbot_role.arn

  logging_level = "INFO"
  guardrail_policies = [data.aws_iam_policy.ReadOnlyAccess.arn]
}

resource "awscc_chatbot_slack_channel_configuration" "test_incidents" {
  configuration_name = "test_incidents"
  slack_channel_id = var.slack_channels["liveops_test_alerts"].channel_id
  slack_workspace_id = var.slack_channels["liveops_test_alerts"].workspace_id

  sns_topic_arns = [
    module.dev_incident_topic.topic_arn
  ]
  iam_role_arn = aws_iam_role.chatbot_role.arn

  logging_level = "INFO"
  guardrail_policies = [data.aws_iam_policy.ReadOnlyAccess.arn]
}

resource "awscc_chatbot_slack_channel_configuration" "prod_incidents" {
  configuration_name = "prod_incidents"
  slack_channel_id = var.slack_channels["liveops_production_alerts"].channel_id
  slack_workspace_id = var.slack_channels["liveops_production_alerts"].workspace_id

  sns_topic_arns = [
    module.prod_incident_topic.topic_arn
  ]
  iam_role_arn = aws_iam_role.chatbot_role.arn

  logging_level = "INFO"
  guardrail_policies = [data.aws_iam_policy.ReadOnlyAccess.arn]
}


data "aws_iam_policy" "ReadOnlyAccess" {
  name = "ReadOnlyAccess"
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
