
resource "aws_ssm_parameter" "ssm_params" {
  count = length(var.names)

  name  = element(var.names, count.index)
  type  = var.type
  value = var.value

  tags = var.tags
}
