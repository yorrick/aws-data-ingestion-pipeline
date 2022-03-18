resource "aws_athena_database" "telemetry_poc" {
  name   = "${terraform.workspace}_telemetry_poc"
  bucket = aws_s3_bucket.telemetry_poc.bucket
}

resource "aws_athena_workgroup" "telemetry_poc" {
  name = "${terraform.workspace}-telemetry_poc"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    # minimum, 10MB
    bytes_scanned_cutoff_per_query     = 10485760

    result_configuration {
      output_location = "s3://${aws_s3_bucket.telemetry_poc.bucket}/athena-results/"
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}