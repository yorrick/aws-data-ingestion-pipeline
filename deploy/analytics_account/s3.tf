
resource "aws_s3_bucket" "athena_bucket" {

  bucket = "aws-athena-query-results-analytics-us-east-1"

  tags = {
    tf_workspace = "default"
  }

  lifecycle {
    prevent_destroy = true
  }

}

module "gs_export_bucket" {
  source          = "../modules/s3-bucket"
  bucket_name     = "phx-external-integration-gamesight-export-${data.aws_region.main.name}"
  backups_enabled = false

  providers = {
    # give default provider, it is not used since backups are not enabled
    aws.backup = aws.backup
  }
}

module "braze_currents_export_bucket" {
  source               = "../modules/s3-bucket"
  bucket_name          = "phx-external-integration-braze-export-${data.aws_region.main.name}"
  backups_enabled      = false

  providers = {
    aws.backup = aws.backup
  }
}


resource "aws_s3_account_public_access_block" "default" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}
