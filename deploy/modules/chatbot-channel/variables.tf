variable "slack_channels" {
  default = {}
  type = map(object({
    channel_id   = string
    workspace_id = string
    sns_topic_policy = string
  }))
}
