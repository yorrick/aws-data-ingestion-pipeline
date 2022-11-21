locals {
  artifacts_bucket_prefix = "phxlabs-${var.account_name}-telemetry-artifacts"
}

module "us-east-1_telemetry_artifacts" {
  source                 = "../modules/artifacts-s3-bucket"
  bucket_prefix          = local.artifacts_bucket_prefix
  providers = {
    aws = aws.us-east-1
  }
}

resource "aws_ssm_parameter" "account_name" {
  name  = "/account/outputs/ACCOUNT_NAME"
  type  = "String"
  value = var.account_name
}
