
locals {
  # aliases can use api key defined at account level, so key remains the same accross cert and prod environments for instance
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


resource "aws_api_gateway_api_key" "hydra_ingest_api" {
  name = "${terraform.workspace}-hydra_ingest"
  description = "Hydra Ingest API Key"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_usage_plan_key" "hydra_ingest_api" {
  key_id        = aws_api_gateway_api_key.hydra_ingest_api.id
  key_type      = "API_KEY"
  usage_plan_id = data.terraform_remote_state.game_environment.outputs.hydra_usage_plan_id
}
