output "sns_topic_arn" {
  value = aws_sns_topic.data_notifications.arn
}

output "sns_topic_name" {
  value = aws_sns_topic.data_notifications.name
}

