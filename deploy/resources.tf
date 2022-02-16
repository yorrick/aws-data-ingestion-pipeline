resource "aws_s3_bucket" "telemetry_poc_yorrick_jansen" {
  bucket = "yorrick-telemetry-poc"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_poc_yorrick_jansen" {
  bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
    }
  }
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

resource "aws_lambda_function" "telemetry_poc" {
  function_name = "telemetry-poc"
  runtime       = "python3.9"
  role          = aws_iam_role.telemetry_poc_lambda.arn

  memory_size = 128
  timeout     = 30
  handler     = "api.main.handler"

  s3_bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.bucket
  s3_key    = "artifacts/lambda.zip"

  environment {
    variables = {
      STREAM_NAME = aws_kinesis_firehose_delivery_stream.telemetry_poc.name
    }
  }

  lifecycle {
    # lambda code is update using bash script for now
    ignore_changes = [s3_key]
  }
}
