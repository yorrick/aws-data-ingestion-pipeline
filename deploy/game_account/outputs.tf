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

resource "aws_ssm_parameter" "account_type" {
  name  = "/account/outputs/ACCOUNT_TYPE"
  type  = "String"
  value = var.account_type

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

output "hosted_zone_name" {
  value = local.create_dns_record ? aws_route53_zone.game_telemetry_phxservices_net[0].name : ""
}

resource "aws_ssm_parameter" "hosted_zone_name" {
  count = local.create_dns_record ? 1 : 0
  name  = "/account/outputs/HOSTED_ZONE_NAME"
  type  = "String"
  value = aws_route53_zone.game_telemetry_phxservices_net[0].name

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "hosted_zone_name_servers" {
  value = local.create_dns_record ? aws_route53_zone.game_telemetry_phxservices_net[0].name_servers : []
}

resource "aws_ssm_parameter" "hosted_zone_name_servers" {
  count = local.create_dns_record ? 1 : 0
  name  = "/account/outputs/HOSTED_ZONE_NAME_SERVERS"
  type  = "StringList"
  value = join(",", aws_route53_zone.game_telemetry_phxservices_net[0].name_servers)

  tags = {
    tf_workspace = terraform.workspace
  }
}
