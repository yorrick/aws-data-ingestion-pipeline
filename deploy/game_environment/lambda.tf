locals {
  function_name = "${terraform.workspace}-telemetry"
  feature_flags_ssm_parameter_name = "/environment/${var.environment_name}/feature_flags"
  model_lock_feature_flag_name = "model_lock"
  model_validation_feature_flag_name = "model_validation"
  appconfig_application_name = "${terraform.workspace}-ingest_api"
  appconfig_environment_name = "${terraform.workspace}-ingest_api_main"
  appconfig_configuration_name = "${terraform.workspace}-ingest_api"
}

module "app_config_configuration" {
  count = var.use_dynamic_configuration_for_telemetry_api ? 1 : 0
  source = "../modules/dynamic-lambda-config"

  ops_account_id = var.ops_account_id
  environment_region = var.environment_region
  account_id = data.aws_caller_identity.current.account_id
  ssm_parameter_name = local.feature_flags_ssm_parameter_name
  ssm_parameter_version = module.feature_flags.version_numbers[0]

  appconfig_application_name = local.appconfig_application_name
  appconfig_environment_name = local.appconfig_environment_name
  appconfig_configuration_name = local.appconfig_configuration_name
}

module "feature_flags" {
  source = "../modules/export"
  names  = [local.feature_flags_ssm_parameter_name]
  value = jsonencode({
    "model_lock": {
      "enabled": var.lock_telemetry_models
    },
    "logging": {
      "log_level": var.log_level,
      "error_logging_mode": var.error_logging_mode
    },
    "models_ttl_in_seconds": var.models_client_caching_ttl_in_seconds,
    "allow_event_id_override": var.allow_event_id_override,
    "kinesis_config": {
      "kinesis_retries_stop_after_in_seconds": var.kinesis_retries_stop_after_in_seconds,
      "kinesis_max_records_per_put": var.kinesis_max_records_per_put,
      "aggregated_record_max_size_in_bytes": var.aggregated_record_max_size_in_bytes,
    },
    "model_validation": {
      "allow_extra_fields": var.model_validation_allow_extra_fields
    }
  })

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_lambda_function" "telemetry" {
  function_name = local.function_name
  runtime       = "python3.9"
  role          = aws_iam_role.telemetry_lambda.arn
  description   = "Ingest API backend for ${terraform.workspace}"

  memory_size = 512
  timeout     = 30
  handler     = "api.main.handler"
  publish     = true

  s3_bucket = "${var.artifacts_bucket_prefix}.${data.aws_region.current.name}"
  s3_key     = var.ingest_app_bootstrap_zip_file_name

  layers = concat(
    [local.ingest_app_bootstrap_layer_arn],
    var.enable_lambda_insights ? [data.terraform_remote_state.game_account.outputs.lambda_insights_layer_arn] : [],
    var.use_dynamic_configuration_for_telemetry_api ? [data.terraform_remote_state.game_account.outputs.lambda_appconfig_layer_arn] : [],
  )

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = merge({
      KINESIS_STREAM_NAME   = aws_kinesis_stream.telemetry.name
      MODEL_STORE_LOCATION  = aws_dynamodb_table.model_version.name

      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      FIREHOSE_OUTPUT_PATH  = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
      REGION                = var.environment_region
      ROOT_PATH             = ""

      ACCOUNT_NAME          = data.terraform_remote_state.game_account.outputs.account_name
      ENVIRONMENT_NAME      = var.environment_name

      # no need to include this in the dynamic config since alias will never change, but underlying key might
      KMS_KEY_ALIAS_FOR_DATA_ENCRYPTION = aws_kms_alias.ingest_app_data_encryption.arn
      HASH_SALT_SECRET_ARN = module.hash_salts_secret.secret_arn

      GIT_COMMIT_HASH       = "unknown"

      USE_DYNAMIC_CONFIGURATION_FOR_TELEMETRY_API = var.use_dynamic_configuration_for_telemetry_api

    }, var.use_dynamic_configuration_for_telemetry_api ? {
      AWS_APPCONFIG_EXTENSION_LOG_LEVEL = "warn"
      AWS_APPCONFIG_EXTENSION_POLL_INTERVAL_SECONDS = var.config_caching_ttl_in_seconds
      CONFIG_ENDPOINT = "http://localhost:2772/applications/${local.appconfig_application_name}/environments/${local.appconfig_environment_name}/configurations/${local.appconfig_configuration_name}"
      MODEL_LOCK_FEATURE_FLAG_NAME = local.model_lock_feature_flag_name
        MODEL_VALIDATION_FEATURE_FLAG_NAME = local.model_validation_feature_flag_name
    } : {
      LOGGING_LEVEL         = var.log_level
      LOCK_TELEMETRY_MODELS = var.lock_telemetry_models
      MODEL_VALIDATION_ALLOW_EXTRA_FIELDS = var.model_validation_allow_extra_fields

      ERROR_LOGGING_MODE    = var.error_logging_mode
      MODELS_TTL_IN_SECONDS = var.models_client_caching_ttl_in_seconds
      ALLOW_EVENT_ID_OVERRIDE = var.allow_event_id_override

      AGGREGATED_RECORD_MAX_SIZE_IN_BYTES = var.aggregated_record_max_size_in_bytes
      KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = var.kinesis_retries_stop_after_in_seconds
      KINESIS_MAX_RECORDS_PER_PUT = var.kinesis_max_records_per_put
    })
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
    application = "hydra-telemetry-aws-ingest"
  }

  depends_on = [
    aws_cloudwatch_log_group.telemetry_lambda
  ]

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.private_with_internet_access: subnet.id]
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
    contains-pii = var.telemetry_contains_pii ? "true" : "false"
    application = "hydra-telemetry-aws-ingest"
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

  memory_size = 256
  timeout     = 300
  handler     = "glue.partition_manager_handler.handler"
  publish     = false

  s3_bucket = "${var.artifacts_bucket_prefix}.${data.aws_region.current.name}"
  s3_key     = var.partition_manager_app_bootstrap_zip_file_name

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      REGION                = var.environment_region
      LOGGING_LEVEL         = "INFO"
      EVENTS_PARTITIONED_PREFIX = var.output_prefix
    }
  }

  reserved_concurrent_executions = var.glue_partition_manager_maximum_concurrency

  lifecycle {
    ignore_changes = [s3_bucket, s3_key, layers]
  }

  tags = {
    Name = terraform.workspace
    application = "hydra-telemetry-aws-ingest"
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
    application = "hydra-telemetry-aws-ingest"
  }
}

