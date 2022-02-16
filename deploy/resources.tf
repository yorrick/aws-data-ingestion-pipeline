resource "aws_s3_bucket" "telemetry_poc_yorrick_jansen" {
  bucket = "yorrick-telemetry-poc"
}

resource "aws_s3_bucket_versioning" "telemetry_poc_yorrick_jansen" {
  bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_poc_yorrick_jansen" {
  bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.id

  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

