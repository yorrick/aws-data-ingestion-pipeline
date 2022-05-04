resource "aws_s3_account_public_access_block" "example" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

locals {
  bucket_prefix = "phxlabs-${var.account_name}-telemetry-artifacts"
}

# FIXME use for_each once TF allows it (https://github.com/hashicorp/terraform/issues/24476)
module "us-east-1_telemetry_artifacts" {
  source                 = "../modules/artifacts-s3-bucket"
  bucket_prefix          = local.bucket_prefix
  providers = {
    aws = aws.us-east-1
  }
}

module "ca-central-1_telemetry_artifacts" {
  source                 = "../modules/artifacts-s3-bucket"
  bucket_prefix          = local.bucket_prefix
  providers = {
    aws = aws.ca-central-1
  }
}
