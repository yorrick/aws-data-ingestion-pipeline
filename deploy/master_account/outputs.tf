output "master_account_hosted_zone_name" {
  value = aws_route53_zone.telemetry_phxservices_net.name
}

resource "aws_ssm_parameter" "master_account_hosted_zone_name" {
  name  = "/account/outputs/MASTER_ACCOUNT_HOSTED_ZONE_NAME"
  type  = "String"
  value = aws_route53_zone.telemetry_phxservices_net.name
}

output "master_account_hosted_zone_id" {
  value = aws_route53_zone.telemetry_phxservices_net.name
}

resource "aws_ssm_parameter" "master_account_hosted_zone_id" {
  name  = "/account/outputs/MASTER_ACCOUNT_HOSTED_ZONE_ID"
  type  = "String"
  value = aws_route53_zone.telemetry_phxservices_net.id
}
