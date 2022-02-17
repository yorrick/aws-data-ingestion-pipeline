resource "aws_athena_database" "telemetry_poc" {
  name   = "telemetry_poc"
  bucket = aws_s3_bucket.telemetry_poc_yorrick_jansen.bucket
}

resource "aws_athena_workgroup" "telemetry_poc" {
  name = "telemetry_poc"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = "s3://${aws_s3_bucket.telemetry_poc_yorrick_jansen.bucket}/athena-results/"
    }
  }
}