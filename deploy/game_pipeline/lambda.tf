data "aws_region" "current" {}

data "archive_file" "telemetry" {
  type             = "zip"
  source_dir      = "../../src"
  output_file_mode = "0666"
  output_path      = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"
}

## resource to bootstrap lambda definition, real lambda def will be uploaded using our packaging script
resource "aws_s3_object" "bootstrap_lambda" {
  bucket = data.terraform_remote_state.game_account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  key    = "artifacts/${terraform.workspace}-lambda.zip"
  source = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  function_name = "${terraform.workspace}-telemetry"
}

resource "aws_lambda_layer_version" "telemetry_libs" {
  s3_bucket = data.terraform_remote_state.game_account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  s3_key     = aws_s3_object.bootstrap_lambda.key

  layer_name = "${terraform.workspace}-telemetry_libs"

  compatible_runtimes = ["python3.9"]

  lifecycle {
    ignore_changes = [s3_key]
  }
}

resource "aws_lambda_function" "telemetry" {
  function_name = local.function_name
  runtime       = "python3.9"
  role          = aws_iam_role.telemetry_lambda.arn
  description   = "Ingest API backend for ${terraform.workspace}"

  memory_size = 256
  timeout     = 30
  handler     = "api.main.handler"
  publish     = true

  s3_bucket = data.terraform_remote_state.game_account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  s3_key     = aws_s3_object.bootstrap_lambda.key

  layers = [
    aws_lambda_layer_version.telemetry_libs.arn
  ]

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      KINESIS_STREAM_NAME   = aws_kinesis_stream.telemetry.name
      MODEL_STORE_LOCATION = var.dynamodb_model_store ? aws_dynamodb_table.model_version.name : "s3://${aws_s3_bucket.telemetry.bucket}/models/"
#      MODEL_STORE_LOCATION = var.dynamodb_model_store ? "${aws_dax_cluster.model_version.configuration_endpoint}#${aws_dynamodb_table.model_version.name}" : "s3://${aws_s3_bucket.telemetry.bucket}/models/"

      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      FIREHOSE_OUTPUT_PATH  = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
      REGION                = var.pipeline_region
      LOGGING_LEVEL         = var.log_level
      ROOT_PATH             = "/${var.api_stage_name}"
      MODELS_TTL_IN_SECONDS = var.models_client_caching_ttl_in_seconds
      ALLOW_EVENT_ID_OVERRIDE = var.allow_timestamp_and_event_id_override
      KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = 20
      ACCOUNT_NAME          = data.terraform_remote_state.game_account.outputs.account_name
      PIPELINE_NAME         = var.pipeline_name

      GIT_COMMIT_HASH       = "unknown"
    }
  }

  reserved_concurrent_executions = var.lambda_reserved_concurrent_executions

  lifecycle {
    ignore_changes = [s3_key, layers, environment[0].variables["GIT_COMMIT_HASH"]]
  }

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_log_group.telemetry_lambda
  ]

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.private_without_internet_access: subnet.id]
    security_group_ids = [
      aws_security_group.lambda_sg.id
    ]
  }
}

resource "aws_lambda_alias" "telemetry" {
  function_name    = aws_lambda_function.telemetry.function_name
  function_version = aws_lambda_function.telemetry.version
  # update packing script when changing this value
  name             = "prod"

  lifecycle {
    ignore_changes = [function_version, description]
  }
}

resource "aws_cloudwatch_log_group" "telemetry_lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}
