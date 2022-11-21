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

output "github_actions_role_arn" {
  value = aws_iam_role.github_actions.arn
}

output "sns_topic_telemetry_api_alarms_arn" {
  value = aws_sns_topic.telemetry_api_alarms.arn
}

resource "aws_ssm_parameter" "account_name" {
  name  = "/account/outputs/ACCOUNT_NAME"
  type  = "String"
  value = var.account_name
}

resource "aws_ssm_parameter" "aws_region" {
  name  = "/account/outputs/AWS_REGION"
  type  = "String"
  value = var.terraform_backend_region
}

resource "aws_ssm_parameter" "terraform_backend_bucket" {
  name  = "/account/outputs/TERRAFORM_BACKEND_BUCKET"
  type  = "String"
  value = "phxlabs-${var.account_name}-ops"
}

resource "aws_ssm_parameter" "tf_var_game_account_remote_state_bucket" {
  name  = "/account/outputs/TF_VAR_game_account_remote_state_bucket"
  type  = "String"
  value = "phxlabs-${var.account_name}-ops"
}

resource "aws_ssm_parameter" "tf_var_terraform_backend_region" {
  name  = "/account/outputs/TF_VAR_terraform_backend_region"
  type  = "String"
  value = var.terraform_backend_region
}

resource "aws_ssm_parameter" "artifacts_bucket_prefix" {
  name  = "/account/outputs/ARTIFACTS_BUCKET_PREFIX"
  type  = "String"
  value = "phxlabs-${var.account_name}-telemetry-artifacts"
}
