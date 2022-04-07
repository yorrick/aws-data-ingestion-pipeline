output "region" {
  value = var.region
}

output "throttle_settings" {
  value = aws_api_gateway_account.account.throttle_settings
}

output "telemetry_artifacts_bucket" {
  value = aws_s3_bucket.telemetry_artifacts.bucket
}
