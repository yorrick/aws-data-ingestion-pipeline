
output "api_endpoint" {
  value = var.validate_acm_certificate ? "https://${aws_route53_record.ingest_api[0].name}" : ""
}

resource "aws_ssm_parameter" "api_endpoint" {
  count = var.validate_acm_certificate ? 1 : 0
  name  = "/environment_alias/${var.environment_alias_name}/outputs/API_ENDPOINT"
  type  = "String"
  value = "https://${aws_route53_record.ingest_api[0].name}"

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "output_environment_name" {
  value = var.environment_name
}

resource "aws_ssm_parameter" "output_environment_name" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/ENVIRONMENT_NAME"
  type  = "String"
  value = var.environment_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "output_subdomain_name" {
  value = var.subdomain_name
}

resource "aws_ssm_parameter" "output_subdomain_name" {
  count = var.subdomain_name != "" ? 1 : 0
  name  = "/environment_alias/${var.environment_alias_name}/outputs/SUBDOMAIN_NAME"
  type  = "String"
  value = var.subdomain_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

# write under "/environment/${var.environment_name}" in SSM Parameter Store so we get API_ENDPOINT in the environment variables when we load environment context
# if multiple alias are targeting the same environment, this will overwrite the previous value
# TODO maybe this is not a good idea, maybe we should have a list of API_ENDPOINTS
resource "aws_ssm_parameter" "environment_api_endpoint" {
  count = var.validate_acm_certificate ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/API_ENDPOINT"
  type  = "String"
  value = "https://${aws_route53_record.ingest_api[0].name}"

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "hosted_zone_name_servers" {
  value = aws_route53_zone.ingest_api.name_servers
}

resource "aws_ssm_parameter" "hosted_zone_name_servers" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/HOSTED_ZONE_NAME_SERVERS"
  type  = "StringList"
  value = join(",", aws_route53_zone.ingest_api.name_servers)

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "hosted_zone_name" {
  value = aws_route53_zone.ingest_api.name
}

resource "aws_ssm_parameter" "hosted_zone_name" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/HOSTED_ZONE_NAME"
  type  = "String"
  value = aws_route53_zone.ingest_api.name

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  api_key = local.use_account_client_key ? data.terraform_remote_state.game_account.outputs.telemetry_api_client_key_value : aws_api_gateway_api_key.ingest_api[0].value
}

output "api_key" {
  value = local.api_key
  sensitive = true
}

resource "aws_ssm_parameter" "api_key" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/API_KEY"
  type  = "SecureString"
  value = local.api_key

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "tf_workspace" {
  value = terraform.workspace
}

resource "aws_ssm_parameter" "tf_workspace" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/TF_WORKSPACE"
  type  = "String"
  value = terraform.workspace

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "environment_alias_name" {
  value = var.environment_alias_name
}

resource "aws_ssm_parameter" "environment_alias_name" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/ENVIRONMENT_ALIAS_NAME"
  type  = "String"
  value = var.environment_alias_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "hydra_api_key" {
  value = aws_api_gateway_api_key.hydra_ingest_api.value
  sensitive = true
}
