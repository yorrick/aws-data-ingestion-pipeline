output "pipeline_region" {
  value = var.pipeline_region
}

output "region" {
  value = var.pipeline_region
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
  value = "${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.pipeline_region}.amazonaws.com"
}

output "api_endpoint" {
  value = "https://${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.pipeline_region}.amazonaws.com/${aws_api_gateway_stage.telemetry.stage_name}"
}




output "databricks_host" {
  value = databricks_mws_workspaces.this.workspace_url
}

output "databricks_token" {
  value     = databricks_mws_workspaces.this.token[0].token_value
  sensitive = true
}
