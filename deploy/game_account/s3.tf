resource "aws_s3_account_public_access_block" "example" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

locals {
  bucket_prefix = "phxlabs-${var.account_name}-telemetry-artifacts"
  main_region_logging_bucket_name = "phxlabs-logging-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
  backup_region_logging_bucket_name = "phxlabs-logging-${data.aws_caller_identity.current.account_id}-${data.aws_region.backup.name}"
}



module "main_region_logging_bucket" {
  source = "../modules/logging-bucket"

  logging_bucket_name = local.main_region_logging_bucket_name

  providers = {
    aws = aws.main
  }
}

module "backup_region_logging_bucket" {
  source = "../modules/logging-bucket"

  logging_bucket_name = local.backup_region_logging_bucket_name

  providers = {
    aws = aws.backup
  }
}

locals {
  ops_bucket_name = "phxlabs-ops-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
}

resource "aws_s3_bucket_logging" "ops_bucket_logging" {
  bucket = local.ops_bucket_name
  target_bucket = local.main_region_logging_bucket_name
  target_prefix = "logs/${local.ops_bucket_name}/"

  provider = aws.main

  depends_on = [
    module.main_region_logging_bucket
  ]
}
