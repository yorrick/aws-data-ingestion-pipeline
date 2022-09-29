resource "aws_route53_zone" "telemetry_phxservices_net" {
  name = var.master_account_hosted_zone_name
}
