resource "aws_acm_certificate" "game_telemetry_phxservices_net" {
  domain_name = aws_route53_zone.game_telemetry_phxservices_net.name
  # add wildcard subdomain so that if it's needed later on we won't need to go trough validation process again
  subject_alternative_names = ["*.${aws_route53_zone.game_telemetry_phxservices_net.name}"]
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_route53_record" "game_telemetry_phxservices_net_validation" {
  for_each = {
    for dvo in aws_acm_certificate.game_telemetry_phxservices_net.domain_validation_options : dvo.domain_name => {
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
  zone_id         = aws_route53_zone.game_telemetry_phxservices_net.zone_id
}

# this cannot work until the NS record is created in master account and propagated (see create_ns_records_for_game_environment command)
resource "aws_acm_certificate_validation" "game_telemetry_phxservices_net" {
  count                   = var.validate_acm_certificate ? 1 : 0
  certificate_arn         = aws_acm_certificate.game_telemetry_phxservices_net.arn
  validation_record_fqdns = [for record in aws_route53_record.game_telemetry_phxservices_net_validation : record.fqdn]
}
