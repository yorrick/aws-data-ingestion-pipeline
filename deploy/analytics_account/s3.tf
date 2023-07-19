
resource "aws_s3_bucket" "athena_bucket" {

  bucket = "aws-athena-query-results-analytics-us-east-1"

  tags = {
    tf_workspace = "default"
  }

  lifecycle {
    prevent_destroy = true
  }

}

resource "aws_s3_bucket" "gs_export_bucket" {

  bucket = "phx-external-integration-gamesight-export-us-east-1"

  tags = {
    tf_workspace = "default"
  }

  lifecycle {
    prevent_destroy = true
  }

}


resource "aws_s3_account_public_access_block" "default" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}