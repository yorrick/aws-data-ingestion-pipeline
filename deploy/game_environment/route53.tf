locals {
  # if we are in prod, only game name is used for subdomain, which would prevent us from having multiple environments in the same prod account
  # but this is not a problem for us, as we have a separate account for each prod environment
#  TODO this is a problem and we should have a flag to disable record creation at env level so we dont end up with clashes
  # main-dev-ember.telemetry.phxservices.net
  # ember.telemetry.phxservices.net
  subdomain_name = join("", [var.account_type != "prod" ? "${replace(var.environment_name, "_", "-")}-${var.account_type}-" : "", var.product_name])
}

resource "aws_route53_zone" "game_telemetry_phxservices_net" {
  name = "${local.subdomain_name}.${var.master_account_hosted_zone_name}"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_domain_name" "telemetry" {
  count           = var.validate_acm_certificate ? 1 : 0
  domain_name     = aws_route53_zone.game_telemetry_phxservices_net.name
  certificate_arn = aws_acm_certificate.game_telemetry_phxservices_net.arn

  # An edge-optimized API endpoint is best for geographically distributed clients
  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-api-endpoint-types.html
  endpoint_configuration {
    types = ["EDGE"]
  }

  depends_on = [aws_acm_certificate_validation.game_telemetry_phxservices_net]
}

resource "aws_api_gateway_base_path_mapping" "telemetry" {
  count       = var.validate_acm_certificate ? 1 : 0
  api_id      = aws_api_gateway_rest_api.telemetry.id
  stage_name  = aws_api_gateway_stage.telemetry.stage_name
  domain_name = aws_api_gateway_domain_name.telemetry[0].domain_name
}

resource "aws_route53_record" "telemetry" {
  count   = var.validate_acm_certificate ? 1 : 0
  zone_id = aws_route53_zone.game_telemetry_phxservices_net.zone_id
  # A records on zone root
  name    = aws_route53_zone.game_telemetry_phxservices_net.name
  type    = "A"

  # no ttl since we use Route53 alias
  alias {
    name                   = aws_api_gateway_domain_name.telemetry[0].cloudfront_domain_name
    zone_id                = aws_api_gateway_domain_name.telemetry[0].cloudfront_zone_id
    evaluate_target_health = true
  }
}
