
resource "aws_api_gateway_usage_plan_key" "ingest_api" {
  key_id        = aws_api_gateway_api_key.ingest_api.id
  key_type      = "API_KEY"
  usage_plan_id = data.terraform_remote_state.game_environment.outputs.usage_plan_id
}

resource "aws_api_gateway_api_key" "ingest_api" {
  name = "${terraform.workspace}-ingest_api"
  description = "Game Ingest API Key"

  tags = {
    tf_workspace = terraform.workspace
  }
}