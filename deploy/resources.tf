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

  lifecycle {
    ignore_changes = [s3_key]
  }
}

resource "aws_iam_role" "telemetry_poc_lambda" {
  name               = "telemetry_poc_lambda"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "firehose_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonKinesisFirehoseFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}
