output "environment_region" {
  value = var.environment_region
}

output "region" {
  value = var.environment_region
}

output "api_id" {
  value = aws_api_gateway_rest_api.telemetry.id
}

output "api_key" {
  value = aws_api_gateway_api_key.telemetry.value
  sensitive = true
}

output "bucket_name" {
  value = aws_s3_bucket.telemetry.bucket
}

output "kinesis_stream_name" {
  value = aws_kinesis_stream.telemetry.name
}

output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "tf_workspace" {
  value = terraform.workspace
}

output "glue_database_name" {
  value = aws_athena_database.telemetry.name
}

output "data_compression_format" {
  value = var.data_compression_format
}

output "firehose_output_path" {
  value = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
}

output "model_store_location" {
  value = aws_dynamodb_table.model_version.name
}

output "api_stage_name" {
  value = "${aws_api_gateway_stage.telemetry.stage_name}"
}

output "api_domain_name" {
  value = "${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com"
}

output "api_endpoint" {
  value = "https://${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com/${aws_api_gateway_stage.telemetry.stage_name}"
}

output "apply_utc_timestamp" {
  value = var.apply_utc_timestamp
}

output "apply_username" {
  value = var.apply_username
}

output "apply_git_commit_hash" {
  value = var.apply_git_commit_hash
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "airflow_bucket_name" {
  value = var.create_airflow_resources ? aws_s3_bucket.telemetry_airflow[0].bucket: ""
}

output "airflow_dag_path" {
  value = var.create_airflow_resources ? "s3://${aws_s3_bucket.telemetry_airflow[0].bucket}/${aws_mwaa_environment.telemetry_airflow[0].dag_s3_path}" : ""
}

output "airflow_webserver_url" {
  value = var.create_airflow_resources ? "https://${aws_mwaa_environment.telemetry_airflow[0].webserver_url}" : ""
}

output "airflow_environment_name" {
  value = var.create_airflow_resources ? aws_mwaa_environment.telemetry_airflow[0].name : ""
}
