resource "aws_s3_bucket" "telemetry_poc" {
  bucket = "${var.resource_prefix}-telemetry-poc"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_poc" {
  bucket = aws_s3_bucket.telemetry_poc.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_versioning" "telemetry_poc" {
  bucket = aws_s3_bucket.telemetry_poc.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_poc" {
  bucket = aws_s3_bucket.telemetry_poc.id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

