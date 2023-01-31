
resource "aws_ssm_parameter" "ssm_params" {
  count = length(var.names)

  name  = element(var.names, count.index)
  type  = "SecureString"
  value = var.value

  tags = var.tags
}
