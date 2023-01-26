locals {
  subdomain_name = var.subdomain_name == "" ? "${replace(data.terraform_remote_state.game_environment.outputs.environment_name, "_", "-")}-${data.terraform_remote_state.game_account.outputs.account_type}-${data.terraform_remote_state.game_account.outputs.product_name}" : var.subdomain_name
}

resource "aws_route53_zone" "ingest_api" {
  name = "${local.subdomain_name}.${var.master_account_hosted_zone_name}"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_acm_certificate" "ingest_api" {
  domain_name = aws_route53_zone.ingest_api.name
  # add wildcard subdomain so that if it's needed later on we won't need to go trough validation process again
  subject_alternative_names = ["*.${aws_route53_zone.ingest_api.name}"]
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_domain_name" "ingest_api" {
  count           = var.validate_acm_certificate ? 1 : 0
  domain_name     = aws_route53_zone.ingest_api.name
  certificate_arn = aws_acm_certificate.ingest_api.arn

  # An edge-optimized API endpoint is best for geographically distributed clients
  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-api-endpoint-types.html
  endpoint_configuration {
    types = ["EDGE"]
  }

  depends_on = [aws_acm_certificate_validation.ingest_api]
}

resource "aws_route53_record" "ingest_api_validation" {
  for_each = {
    for dvo in aws_acm_certificate.ingest_api.domain_validation_options : dvo.domain_name => {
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
  zone_id         = aws_route53_zone.ingest_api.zone_id
}

# this cannot work until the NS record is created in master account and propagated (see create_ns_records command)
resource "aws_acm_certificate_validation" "ingest_api" {
  count                   = var.validate_acm_certificate ? 1 : 0
  certificate_arn         = aws_acm_certificate.ingest_api.arn
  validation_record_fqdns = [for record in aws_route53_record.ingest_api_validation : record.fqdn]
}


resource "aws_api_gateway_base_path_mapping" "ingest_api" {
  count       = var.validate_acm_certificate ? 1 : 0
  api_id      = data.terraform_remote_state.game_environment.outputs.api_id
  stage_name  = data.terraform_remote_state.game_environment.outputs.api_stage_name
  domain_name = aws_api_gateway_domain_name.ingest_api[0].domain_name
}

resource "aws_route53_record" "ingest_api" {
  count   = var.validate_acm_certificate ? 1 : 0
  zone_id = aws_route53_zone.ingest_api.zone_id
  # A records on zone root
  name    = aws_route53_zone.ingest_api.name
  type    = "A"

  # no ttl since we use Route53 alias
  alias {
    name                   = aws_api_gateway_domain_name.ingest_api[0].cloudfront_domain_name
    zone_id                = aws_api_gateway_domain_name.ingest_api[0].cloudfront_zone_id
    evaluate_target_health = true
  }
}
