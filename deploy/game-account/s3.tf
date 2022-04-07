resource "aws_s3_account_public_access_block" "example" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket" "telemetry_artifacts" {
  bucket = "phxlabs-telemetry-artifacts"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_artifacts" {
  bucket = aws_s3_bucket.telemetry_artifacts.bucket

  rule {
    apply_server_side_encryption_by_default {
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
