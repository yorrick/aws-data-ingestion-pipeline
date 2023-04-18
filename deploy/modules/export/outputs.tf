output "arns" {
  value = [for param in aws_ssm_parameter.ssm_params: param.arn]
}

output "version_numbers" {
  value = [for param in aws_ssm_parameter.ssm_params: param.version]
}
