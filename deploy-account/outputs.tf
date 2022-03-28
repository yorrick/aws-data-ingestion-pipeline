output "region" {
  value = var.region
}

output "throttle_settings" {
  value = aws_api_gateway_account.account.throttle_settings
}
