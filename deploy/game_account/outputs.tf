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

output "account_type" {
  value = var.account_type
}

output "athena_result_prefix" {
  value = var.athena_result_prefix
}

output "lambda_insights_layer_arn" {
  value = var.lambda_insights_layer_arn
}

output "lambda_appconfig_layer_arn" {
  value = var.lambda_appconfig_layer_arn
}

resource "aws_ssm_parameter" "account_type" {
  name  = "/account/outputs/ACCOUNT_TYPE"
  type  = "String"
  value = var.account_type

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "ops_account_id" {
  name  = "/account/outputs/OPS_ACCOUNT_ID"
  type  = "String"
  value = var.ops_account_id

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "product_name" {
  value = var.product_name
}

resource "aws_ssm_parameter" "product_name" {
  name  = "/account/outputs/PRODUCT_NAME"
  type  = "String"
  value = var.product_name

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "github_actions_role_arn" {
  value = aws_iam_role.github_actions.arn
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
  value = "arn:aws:s3:us-east-1:${data.aws_caller_identity.current.account_id}:accesspoint/ops"
}

resource "aws_ssm_parameter" "tf_var_game_account_remote_state_bucket" {
  name  = "/account/outputs/TF_VAR_game_account_remote_state_bucket"
  type  = "String"
  value = "arn:aws:s3:us-east-1:${data.aws_caller_identity.current.account_id}:accesspoint/ops"
}

resource "aws_ssm_parameter" "tf_var_terraform_backend_region" {
  name  = "/account/outputs/TF_VAR_terraform_backend_region"
  type  = "String"
  value = var.terraform_backend_region
}

module "telemetry_api_client_key_id" {
  count = local.create_client_key ? 1 : 0
  source = "../modules/export"
  names  = ["/account/outputs/TELEMETRY_API_CLIENT_KEY_ID"]
  value = aws_api_gateway_api_key.client_key[0].id
}

output "telemetry_api_client_key_id" {
  value = local.create_client_key ? aws_api_gateway_api_key.client_key[0].id : ""
}

output "telemetry_api_client_key_value" {
  value = local.create_client_key ? aws_api_gateway_api_key.client_key[0].value : ""
  sensitive = true
}

output "main_region_logging_bucket_name" {
  value = local.main_region_logging_bucket_name
}

output "backup_region_logging_bucket_name" {
  value = module.backup_region_logging_bucket.bucket_name
}
