
module "chatbot_channels" {
  source = "../modules/chatbot-channel"

  slack_channels = {
    liveops-operations-alerts = {
      channel_id   = "C055G6ANZ42"
      workspace_id = "T02H74TGF"
    }
    liveops-internal-alerts = {
      channel_id   = "C03G4JFPHSQ"
      workspace_id = "T02H74TGF"
    }
    liveops-phoenix-facing-alerts = {
      # TODO change this for id of #liveops-phoenix-facing-alerts slack channel
      channel_id   = "C03G4JFPHSQ"
      workspace_id = "T02H74TGF"
    }
    liveops-client-facing-alerts = {
      channel_id   = "C03EH1ZTBAS"
      workspace_id = "T02H74TGF"
    }
  }
}
