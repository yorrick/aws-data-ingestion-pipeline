resource "aws_s3_bucket" "telemetry" {
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry" {
  bucket = aws_s3_bucket.telemetry.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_intelligent_tiering_configuration" "telemetry" {
  bucket = aws_s3_bucket.telemetry.bucket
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

