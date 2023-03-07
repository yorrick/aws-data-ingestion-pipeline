data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "telemetry_artifacts" {
  bucket = "${var.bucket_prefix}.${data.aws_region.current.name}"
}

resource "aws_s3_bucket_ownership_controls" "telemetry_artifacts" {
  bucket = aws_s3_bucket.telemetry_artifacts.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_artifacts" {
  bucket = aws_s3_bucket.telemetry_artifacts.bucket

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_arn == null ? "arn:aws:kms:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3" : var.kms_key_arn
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "telemetry_artifacts" {
  bucket = aws_s3_bucket.telemetry_artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_artifacts" {
  bucket = aws_s3_bucket.telemetry_artifacts.id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}
