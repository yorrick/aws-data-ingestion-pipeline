output "pipeline_region" {
  value = var.pipeline_region
}

output "region" {
  value = var.pipeline_region
}

output "api_id" {
  value = aws_api_gateway_rest_api.telemetry_poc.id
}

output "api_key" {
  value = aws_api_gateway_api_key.telemetry_poc.value
  sensitive = true
}

output "bucket_name" {
  value = aws_s3_bucket.telemetry_poc.bucket
}

output "kinesis_stream_name" {
  value = aws_kinesis_stream.telemetry_poc.name
}

output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "glue_database_name" {
  value = aws_athena_database.telemetry_poc.name
}

output "firehose_output_path" {
  value = "s3://${aws_s3_bucket.telemetry_poc.bucket}/${var.output_prefix}/"
}

output "model_store_location" {
  value = "s3://${aws_s3_bucket.telemetry_poc.bucket}/models/"
}

output "api_stage_name" {
  value = "${aws_api_gateway_stage.telemetry_poc.stage_name}"
}

output "api_domain_name" {
  value = "${aws_api_gateway_rest_api.telemetry_poc.id}.execute-api.${var.pipeline_region}.amazonaws.com"
}

output "api_endpoint" {
  value = "https://${aws_api_gateway_rest_api.telemetry_poc.id}.execute-api.${var.pipeline_region}.amazonaws.com/${aws_api_gateway_stage.telemetry_poc.stage_name}"
}