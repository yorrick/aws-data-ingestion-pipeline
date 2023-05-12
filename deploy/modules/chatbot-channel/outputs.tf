output "channel_arns" {
  value = {for channel in awscc_chatbot_slack_channel_configuration.slack_channel_configuration : channel.configuration_name => channel.arn}
}