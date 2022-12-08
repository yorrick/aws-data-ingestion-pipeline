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
