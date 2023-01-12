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
  value = var.support_dns_switch_for_multiple_environments ? aws_route53_zone.game_telemetry_phxservices_net[0].name : ""
}

resource "aws_ssm_parameter" "hosted_zone_name" {
  count = var.support_dns_switch_for_multiple_environments ? 1 : 0
  name  = "/account/outputs/HOSTED_ZONE_NAME"
  type  = "String"
  value = aws_route53_zone.game_telemetry_phxservices_net[0].name

  tags = {
    tf_workspace = terraform.workspace
  }
}

output "hosted_zone_name_servers" {
  value = var.support_dns_switch_for_multiple_environments ? aws_route53_zone.game_telemetry_phxservices_net[0].name_servers : []
}

resource "aws_ssm_parameter" "hosted_zone_name_servers" {
  count = var.support_dns_switch_for_multiple_environments ? 1 : 0
  name  = "/account/outputs/HOSTED_ZONE_NAME_SERVERS"
  type  = "StringList"
  value = join(",", aws_route53_zone.game_telemetry_phxservices_net[0].name_servers)

  tags = {
    tf_workspace = terraform.workspace
  }
}
