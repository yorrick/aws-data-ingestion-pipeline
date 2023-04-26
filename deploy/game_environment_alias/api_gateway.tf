
locals {
  use_account_client_key = data.terraform_remote_state.game_account.outputs.telemetry_api_client_key_id != ""
}

resource "aws_api_gateway_api_key" "ingest_api" {
  count = local.use_account_client_key ? 0 : 1
  name = "${terraform.workspace}-telemetry"
  description = "Game Ingest API Key"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_usage_plan_key" "ingest_api" {
  count = local.use_account_client_key ? 0 : 1
  key_id        = aws_api_gateway_api_key.ingest_api[0].id
  key_type      = "API_KEY"
  usage_plan_id = data.terraform_remote_state.game_environment.outputs.usage_plan_id
}

resource "aws_api_gateway_usage_plan_key" "account_client_key" {
  count         = local.use_account_client_key ? 1 : 0
  key_id        = data.terraform_remote_state.game_account.outputs.telemetry_api_client_key_id
  key_type      = "API_KEY"
  usage_plan_id = data.terraform_remote_state.game_environment.outputs.usage_plan_id
}
