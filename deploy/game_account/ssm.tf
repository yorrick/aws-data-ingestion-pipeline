# All parameters under "/account/terraform_variables/" are given to terraform
# as variables during apply
resource "aws_ssm_parameter" "support_dns_switch_for_multiple_environments" {
  name  = "/account/terraform_variables/support_dns_switch_for_multiple_environments"
  type  = "String"
  value = var.support_dns_switch_for_multiple_environments
}


resource "aws_ssm_parameter" "validate_acm_certificate" {
  name  = "/account/terraform_variables/validate_acm_certificate"
  type  = "String"
  value = var.validate_acm_certificate

  tags = {
    tf_workspace = terraform.workspace
  }
}