
locals {
  create_dns_record = length(var.ingest_api_dns_switch_info) > 0 ? true : false

  ingest_api_dns_switch_info_map = length(var.ingest_api_dns_switch_info) > 0 ? regex("(?P<subdomain>[a-z\\d-]+):(?P<api_id>[a-z\\d]+)", var.ingest_api_dns_switch_info) : {
    subdomain = ""
    api_id    = ""
  }
  dns_switch_subdomain = local.ingest_api_dns_switch_info_map["subdomain"]
  dns_switch_ingest_api_id = local.ingest_api_dns_switch_info_map["api_id"]
}

resource "aws_route53_zone" "game_telemetry_phxservices_net" {
  count = local.create_dns_record ? 1 : 0
  name = "${local.dns_switch_subdomain}.${var.master_account_hosted_zone_name}"
}

resource "aws_acm_certificate" "game_telemetry_phxservices_net" {
  count = local.create_dns_record ? 1 : 0
  domain_name = aws_route53_zone.game_telemetry_phxservices_net[0].name
  # add wildcard subdomain so that if it's needed later on we won't need to go trough validation process again
  subject_alternative_names = ["*.${aws_route53_zone.game_telemetry_phxservices_net[0].name}"]
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "game_telemetry_phxservices_net_validation" {
  for_each = {
    for dvo in (local.create_dns_record ? aws_acm_certificate.game_telemetry_phxservices_net[0].domain_validation_options: []) : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = aws_route53_zone.game_telemetry_phxservices_net[0].zone_id
}


# this cannot work until the NS record is created in master account and propagated (see create_ns_records command)
resource "aws_acm_certificate_validation" "game_telemetry_phxservices_net" {
  count                   = var.validate_ingest_api_dns_switch_certificate && local.create_dns_record ? 1 : 0
  certificate_arn         = aws_acm_certificate.game_telemetry_phxservices_net[0].arn
  validation_record_fqdns = [for record in aws_route53_record.game_telemetry_phxservices_net_validation : record.fqdn]
}




#TODO
#0. Create zone ember.telemetry.phxservices.net and custom domain name
#1. Use the same mechanism for certification validation
#2. Create records in the zone, and aws_api_gateway_base_path_mapping, using an 'enable' feature flag (we'll need to give api id and stage name to be
# able to create the mapping)
#3. A record would actually not change, it's the APIG mapping that would change


resource "aws_api_gateway_domain_name" "ingest_api_dns_switch" {
  count           = var.validate_ingest_api_dns_switch_certificate && local.create_dns_record ? 1 : 0
  domain_name     = aws_route53_zone.game_telemetry_phxservices_net[0].name
  certificate_arn = aws_acm_certificate.game_telemetry_phxservices_net[0].arn

  # An edge-optimized API endpoint is best for geographically distributed clients
  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-api-endpoint-types.html
  endpoint_configuration {
    types = ["EDGE"]
  }

  depends_on = [aws_acm_certificate_validation.game_telemetry_phxservices_net[0]]
}

resource "aws_api_gateway_base_path_mapping" "ingest_api_dns_switch" {
  count       = var.validate_ingest_api_dns_switch_certificate && local.create_dns_record ? 1 : 0
  api_id      = local.dns_switch_ingest_api_id
  stage_name  = var.ingest_api_stage_name
  domain_name = aws_api_gateway_domain_name.ingest_api_dns_switch[0].domain_name
}

resource "aws_route53_record" "ingest_api_dns_switch" {
  count   = var.validate_ingest_api_dns_switch_certificate && local.create_dns_record ? 1 : 0
  zone_id = aws_route53_zone.game_telemetry_phxservices_net[0].zone_id
  # A records on zone root
  name    = aws_route53_zone.game_telemetry_phxservices_net[0].name
  type    = "A"

  # no ttl since we use Route53 alias
  alias {
    name                   = aws_api_gateway_domain_name.ingest_api_dns_switch[0].cloudfront_domain_name
    zone_id                = aws_api_gateway_domain_name.ingest_api_dns_switch[0].cloudfront_zone_id
    evaluate_target_health = true
  }
}
