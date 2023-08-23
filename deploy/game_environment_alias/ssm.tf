resource "aws_ssm_parameter" "validate_acm_certificate" {
  name  = "/environment_alias/${var.environment_alias_name}/terraform_variables/validate_acm_certificate"
  type  = "String"
  value = var.validate_acm_certificate

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "environment_name" {
  name  = "/environment_alias/${var.environment_alias_name}/terraform_variables/environment_name"
  type  = "String"
  value = var.environment_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "subdomain_name" {
  count = var.subdomain_name != "" ? 1 : 0
  name  = "/environment_alias/${var.environment_alias_name}/terraform_variables/subdomain_name"
  type  = "String"
  value = var.subdomain_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "hydra_api_key" {
  name  = "/environment_alias/${var.environment_alias_name}/outputs/HYDRA_API_KEY"
  type  = "SecureString"
  value = aws_api_gateway_api_key.hydra_ingest_api.value

  tags = {
    tf_workspace = terraform.workspace
  }
}
