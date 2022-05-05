resource "aws_athena_database" "telemetry" {
  name   = "${terraform.workspace}_telemetry"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_workgroup" "telemetry" {
  name = "${terraform.workspace}-telemetry"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    # minimum is 10MB, 1GB for now
    bytes_scanned_cutoff_per_query     = pow(1024, 3)

    result_configuration {
      output_location = "s3://${aws_s3_bucket.telemetry.bucket}/athena-results/"
      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}