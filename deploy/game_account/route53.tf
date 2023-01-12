
locals {
  # ember.telemetry.phxservices.net for prod
  # dev-ember.telemetry.phxservices.net for dev
  subdomain_name = join("", [var.account_type != "prod" ? "${var.account_type}-" : "", var.product_name])
}

resource "aws_route53_zone" "game_telemetry_phxservices_net" {
  count = var.support_dns_switch_for_multiple_environments ? 1 : 0
  name = "${local.subdomain_name}.${var.master_account_hosted_zone_name}"

  tags = {
    tf_workspace = terraform.workspace
  }
}


#TODO
#0. Create zone ember.telemetry.phxservices.net and custom domain name
#1. Use the same mechanism for certification validation
#2. Create records in the zone, and aws_api_gateway_base_path_mapping, using an 'enable' feature flag (we'll need to give api id and stage name to be
# able to create the mapping)
#3. A record would actually not change, it's the APIG mapping that would change


#resource "aws_api_gateway_domain_name" "telemetry" {
#  count           = var.validate_acm_certificate ? 1 : 0
#  domain_name     = aws_route53_zone.game_telemetry_phxservices_net.name
#  certificate_arn = aws_acm_certificate.game_telemetry_phxservices_net.arn
#
#  # An edge-optimized API endpoint is best for geographically distributed clients
#  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-api-endpoint-types.html
#  endpoint_configuration {
#    types = ["EDGE"]
#  }
#
#  depends_on = [aws_acm_certificate_validation.game_telemetry_phxservices_net]
#}
#
#resource "aws_api_gateway_base_path_mapping" "telemetry" {
#  count       = var.validate_acm_certificate ? 1 : 0
#  api_id      = aws_api_gateway_rest_api.telemetry.id
#  stage_name  = aws_api_gateway_stage.telemetry.stage_name
#  domain_name = aws_api_gateway_domain_name.telemetry[0].domain_name
#}
#
#resource "aws_route53_record" "telemetry" {
#  count   = var.validate_acm_certificate ? 1 : 0
#  zone_id = aws_route53_zone.game_telemetry_phxservices_net.zone_id
#  # A records on zone root
#  name    = aws_route53_zone.game_telemetry_phxservices_net.name
#  type    = "A"
#
#  # no ttl since we use Route53 alias
#  alias {
#    name                   = aws_api_gateway_domain_name.telemetry[0].cloudfront_domain_name
#    zone_id                = aws_api_gateway_domain_name.telemetry[0].cloudfront_zone_id
#    evaluate_target_health = true
#  }
#}
