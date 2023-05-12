resource "aws_ssm_parameter" "artifacts_bucket_prefix" {
  name  = "/account/outputs/ARTIFACTS_BUCKET_PREFIX"
  type  = "String"
  value = local.artifacts_bucket_prefix
}

resource "aws_ssm_parameter" "aws_region" {
  name  = "/account/outputs/AWS_REGION"
  type  = "String"
  value = var.terraform_backend_region
}

resource "aws_ssm_parameter" "ssm_instance_profile_arn" {
  name  = "/account/outputs/SSM_INSTANCE_PROFILE_ARN"
  type  = "String"
  value = aws_iam_instance_profile.ssm.arn
}

resource "aws_ssm_parameter" "org_id" {
  name  = "/account/outputs/ORG_ID"
  type  = "String"
  value = data.aws_organizations_organization.organization.id
}

resource "aws_ssm_parameter" "ops_account_id" {
  name  = "/account/outputs/ACCOUNT_ID"
  type  = "String"
  value = data.aws_caller_identity.current.account_id

  tags = {
    tf_workspace = terraform.workspace
  }
}