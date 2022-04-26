output "main_region" {
  value = var.main_region
}

output "api_gateway_cloudwatch_role_arn" {
  value = aws_iam_role.aws_api_gateway_account.arn
}

output "telemetry_artifacts_buckets" {
  value = {
    ca-central-1 = module.ca-central-1_telemetry_artifacts.bucket_name
    us-east-1 = module.us-east-1_telemetry_artifacts.bucket_name
  }
}