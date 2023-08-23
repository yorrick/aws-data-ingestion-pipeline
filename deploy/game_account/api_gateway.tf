
locals {
  create_client_key = var.telemetry_api_client_key != ""
}

# this exists so we can explicitly set key value
resource "aws_api_gateway_api_key" "client_key" {
  count = local.create_client_key ? 1 : 0
  name = "account-telemetry-client-key"
  description = "Key for clients of Telemetry API, defined at account level since keys must be unique in an account"

  value = var.telemetry_api_client_key

  tags = {
    tf_workspace = terraform.workspace
  }
}
