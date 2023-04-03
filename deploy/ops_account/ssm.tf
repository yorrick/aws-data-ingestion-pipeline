resource "aws_ssm_parameter" "extra_whitelisted_ips" {
  count = length(var.extra_whitelisted_ips) > 0 ? 1 : 0
  name  = "/account/terraform_variables/extra_whitelisted_ips"
  type  = "StringList"
  value = join(",", var.extra_whitelisted_ips)

  tags = {
    tf_workspace = terraform.workspace
  }
}
