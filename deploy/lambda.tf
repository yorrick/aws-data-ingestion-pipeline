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
