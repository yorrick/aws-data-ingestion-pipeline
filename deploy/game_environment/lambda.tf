data "aws_region" "current" {}

locals {
  function_name = "${terraform.workspace}-telemetry"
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

  s3_bucket = "${var.artifacts_bucket_prefix}.${data.aws_region.current.name}"
  s3_key     = var.ingest_app_bootstrap_zip_file_name

  layers = concat(
    [var.ingest_app_bootstrap_layer_arn],
    var.enable_lambda_insights ? [data.terraform_remote_state.game_account.outputs.lambda_insights_layer_arn] : [],
    [data.terraform_remote_state.game_account.outputs.lambda_appconfig_layer_arn],
  )

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      KINESIS_STREAM_NAME   = aws_kinesis_stream.telemetry.name
      MODEL_STORE_LOCATION  = aws_dynamodb_table.model_version.name

      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      FIREHOSE_OUTPUT_PATH  = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
      REGION                = var.environment_region
      ROOT_PATH             = ""

      # TODO put this in AppConfig
      LOGGING_LEVEL         = var.log_level
      # TODO put this in AppConfig
      MODELS_TTL_IN_SECONDS = var.models_client_caching_ttl_in_seconds
      # TODO put this in AppConfig
      ALLOW_EVENT_ID_OVERRIDE = var.allow_event_id_override
      # TODO put this in AppConfig
      AGGREGATED_RECORD_MAX_SIZE_IN_BYTES = var.aggregated_record_max_size_in_bytes
      # TODO put this in AppConfig
      KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = 20
      # TODO put this in AppConfig
      KINESIS_MAX_RECORDS_PER_PUT = 500

      ACCOUNT_NAME          = data.terraform_remote_state.game_account.outputs.account_name
      ENVIRONMENT_NAME      = var.environment_name

      GIT_COMMIT_HASH       = "unknown"

      # AppConfig extension uses the same logging level values as python logger
      AWS_APPCONFIG_EXTENSION_LOG_LEVEL = var.log_level
      AWS_APPCONFIG_EXTENSION_POLL_INTERVAL_SECONDS = var.config_caching_ttl_in_seconds

      CONFIG_ENDPOINT = "http://localhost:2772/applications/${local.appconfig_application_name}/environments/${local.appconfig_environment_name}/configurations/${local.appconfig_configuration_name}"
      MODEL_LOCK_FEATURE_FLAG_NAME = local.model_lock_feature_flag_name
    }
  }

  reserved_concurrent_executions = var.lambda_reserved_concurrent_executions

  lifecycle {
    ignore_changes = [
      s3_bucket, s3_key,
      layers[0],
      environment[0].variables["GIT_COMMIT_HASH"]]
  }

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_log_group.telemetry_lambda
  ]

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.airflow_private_with_internet_access: subnet.id]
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
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}


locals {
  glue_partition_manager_function_name = "${terraform.workspace}-glue_partition_manager"
}

resource "aws_lambda_function" "glue_partition_manager" {
  function_name = local.glue_partition_manager_function_name
  runtime       = "python3.9"
  role          = aws_iam_role.glue_partition_manager_lambda.arn
  description   = "Creates partitions for Glue tables ${terraform.workspace}"

  memory_size = 128
  timeout     = 30
  handler     = "glue.partition_manager_handler.handler"
  publish     = true

  s3_bucket = "${var.artifacts_bucket_prefix}.${data.aws_region.current.name}"
  s3_key     = var.partition_manager_app_bootstrap_zip_file_name

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      REGION                = var.environment_region
      LOGGING_LEVEL         = var.log_level
      EVENTS_PARTITIONED_PREFIX = var.output_prefix
    }
  }

  # partition_manager does not support concurrent executions (to make it so, we'd need to make it ignore
  # partition creation failures when partitions already exist)
  reserved_concurrent_executions = 1

  lifecycle {
    ignore_changes = [s3_bucket, s3_key, layers]
  }

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_log_group.glue_partition_manager_lambda
  ]

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.private_without_internet_access: subnet.id]
    security_group_ids = [
      aws_security_group.lambda_sg.id
    ]
  }
}

resource "aws_cloudwatch_log_group" "glue_partition_manager_lambda" {
  name              = "/aws/lambda/${local.glue_partition_manager_function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

