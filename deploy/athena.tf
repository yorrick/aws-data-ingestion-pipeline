resource "aws_athena_database" "telemetry_poc" {
  name   = "telemetry_poc"
  bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.bucket
}

