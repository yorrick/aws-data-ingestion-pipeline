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
