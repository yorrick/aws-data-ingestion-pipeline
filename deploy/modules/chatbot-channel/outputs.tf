output "channel_arns" {
  value = {
    for channel in awscc_chatbot_slack_channel_configuration.slack_channel_configuration :
      channel.configuration_name => channel.arn
  }
}

output "sns_topic_arns" {
  value = {
    for channel in awscc_chatbot_slack_channel_configuration.slack_channel_configuration :
      channel.configuration_name => module.sns_topic[channel.configuration_name].topic_arn
  }
}
