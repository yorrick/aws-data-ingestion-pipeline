
module "chatbot_channels" {
  source = "../modules/chatbot-channel"

  slack_channels = {
    liveops-operations-alerts = {
      channel_id   = "C055G6ANZ42"
      workspace_id = "T02H74TGF"
      sns_topic_policy = ""
    }
    liveops-internal-alerts = {
      channel_id   = "C03G4JFPHSQ"
      workspace_id = "T02H74TGF"
      sns_topic_policy = ""
    }
    liveops-phoenix-facing-alerts = {
      channel_id   = "C05P6E5UM4N"
      workspace_id = "T02H74TGF"
      sns_topic_policy = ""
    }
    liveops-client-facing-alerts = {
      channel_id   = "C03EH1ZTBAS"
      workspace_id = "T02H74TGF"
      sns_topic_policy = ""
    }
  }
}
