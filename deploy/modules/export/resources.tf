#resource "aws_ssm_parameter" "terraform_variables" {
#  name  = "/environment/${var.environment_name}/terraform_variables/enable_kinesis_shard_level_metrics"
#  type  = "String"
#  value = var.enable_kinesis_shard_level_metrics
#
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}

resource "aws_ssm_parameter" "terraform_variables" {
  count = length(var.names)

  name  = element(var.names, count.index)
  type  = "SecureString"
  value = var.value

  tags = var.tags
}
