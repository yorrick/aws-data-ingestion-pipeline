resource "aws_s3_bucket" "telemetry_poc" {
  bucket = "${replace(terraform.workspace, "_", "-")}-telemetry-poc"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_poc" {
  bucket = aws_s3_bucket.telemetry_poc.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }

    bucket_key_enabled = true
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

resource "aws_s3_bucket_intelligent_tiering_configuration" "telemetry_poc" {
  bucket = aws_s3_bucket.telemetry_poc.bucket
  name   = "event-transition-to-intelligent-tiering"

  filter {
    prefix = "${var.output_prefix}/"
  }

  tiering {
    access_tier = "ARCHIVE_ACCESS"
    days        = 365
  }

  tiering {
    access_tier = "DEEP_ARCHIVE_ACCESS"
    days        = 730
  }
}

