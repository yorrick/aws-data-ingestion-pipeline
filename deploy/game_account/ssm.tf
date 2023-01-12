# All parameters under "/account/terraform_variables/" are given to terraform
# as variables during apply
resource "aws_ssm_parameter" "support_dns_switch_for_multiple_environments" {
  name  = "/account/terraform_variables/support_dns_switch_for_multiple_environments"
  type  = "String"
  value = var.support_dns_switch_for_multiple_environments
}
