resource "aws_athena_database" "telemetry" {
  name   = "${terraform.workspace}_telemetry"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "client_performance" {
  name   = "${terraform.workspace}_client_performance"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "client_performance_ci_cd" {
  name   = "${terraform.workspace}_client_performance_ci_cd"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "client_performance_dev" {
  name   = "${terraform.workspace}_client_performance_dev"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_workgroup" "telemetry" {
  name = "${terraform.workspace}-telemetry"
  description = "Workgroup for ${terraform.workspace} environment"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = var.gb_scanned_cutoff_per_query * pow(1024, 3)

    result_configuration {
      output_location = "s3://${aws_s3_bucket.telemetry.bucket}/athena-results/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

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