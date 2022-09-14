resource "aws_ssm_parameter" "account_name" {
  name  = "account_name"
  type  = "String"
  value = var.account_name
}