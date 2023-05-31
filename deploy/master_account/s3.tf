resource "aws_s3_account_public_access_block" "default" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

locals {
  main_region_logging_bucket_name = "phxlabs-logging-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
}

module "main_region_logging_bucket" {
  source = "../modules/logging-bucket"

  logging_bucket_name = local.main_region_logging_bucket_name

  providers = {
    aws = aws.main
  }
}


resource "aws_s3_bucket_logging" "ops_bucket_logging" {
  for_each = toset([
    "cf-templates-1mw8cpt5yk2ri-us-east-1",
    "config-bucket-${data.aws_caller_identity.current.account_id}",
    "phxlabs-cost-usage-reports-us-east-1",
    "phxlabs-phxlabs-ops",
  ])

  bucket = each.value
  target_bucket = local.main_region_logging_bucket_name
  target_prefix = "logs/${each.value}/"

  provider = aws.main

  depends_on = [
    module.main_region_logging_bucket
  ]
}
