output "terraform_backend_region" {
  value = var.terraform_backend_region
}

output "api_gateway_cloudwatch_role_arn" {
  value = aws_iam_role.aws_api_gateway_account.arn
}

output "artifacts_bucket_prefix" {
  value = local.bucket_prefix
}

output "account_name" {
  value = var.account_name
}

output "telemetry_artifacts_buckets" {
  value = {
    ca-central-1 = module.ca-central-1_telemetry_artifacts.bucket_name
    us-east-1 = module.us-east-1_telemetry_artifacts.bucket_name
  }
}

output "sns_topic_telemetry_api_alarms_arn" {
  value = aws_sns_topic.telemetry_api_alarms.arn
}
