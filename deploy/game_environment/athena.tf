resource "aws_athena_database" "telemetry" {
  name   = "${terraform.workspace}_telemetry"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed" {
  name   = "${terraform.workspace}_processed"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed_ci_cd" {
  name   = "${terraform.workspace}_processed_ci_cd"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "processed_dev" {
  name   = "${terraform.workspace}_processed_dev"
  bucket = aws_s3_bucket.telemetry.bucket
}

resource "aws_athena_database" "braze_exports_contents" {
  name   = "${terraform.workspace}_processed_braze_export_contents"
  bucket = aws_s3_bucket.telemetry.bucket
#  location = "s3://${aws_s3_bucket.telemetry.bucket}/${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/${terraform.workspace}_processed_braze_export_contents/"
}

resource "aws_athena_database" "braze_exports_metadata" {
  name   = "${terraform.workspace}_processed_braze_export_metadata"
  bucket = aws_s3_bucket.telemetry.bucket
#    location = "s3://${aws_s3_bucket.telemetry.bucket}/${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/${terraform.workspace}_processed_braze_export_metadata/"
}

resource "aws_athena_workgroup" "telemetry" {
  name = "${terraform.workspace}-telemetry"
  description = "Workgroup for ${terraform.workspace} environment"

  configuration {
    enforce_workgroup_configuration    = false
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = var.gb_scanned_cutoff_per_query * pow(1024, 3)

    result_configuration {
      output_location = "s3://${aws_s3_bucket.telemetry.bucket}/${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }

    engine_version {
      selected_engine_version = var.use_athena_v3 ? "Athena engine version 3" : "AUTO"
    }
  }


  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

module "log_athena_events" {
  source = "../modules/eventbridge-to-cloudwatch-logs"

  event_pattern = jsonencode({
    "source": ["aws.athena"]
  })

  resources_name = "${terraform.workspace}-all_athena_events"
  kms_key_arn = aws_kms_alias.cloudwatch_log_group.arn

  # 1001 or 1002 => Data error
  # https://docs.aws.amazon.com/athena/latest/ug/error-reference.html
  failure_log_filter_pattern = "{ ($.detail.currentState = \"FAILED\") && ($.detail.athenaError.errorCategory = 2) && ($.detail.athenaError.errorType = 1001) }"
  metric_namespace = "HydraSkynet/TelemetryIngest"
  metric_name = "AthenaDataError"
  dimensions = {
    # TODO if we get too many errors maybe we should have different workgroups for dev and prod, and monitor only prod workgroup, or find out if one of 1001,1002 would be sufficient to catch data corruption errors
    # 1002 happened already for "Cannot check if timestamp(3) is BETWEEN varchar(10) and varchar(10)"
    Environment = "$.detail.workgroupName"
  }

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

