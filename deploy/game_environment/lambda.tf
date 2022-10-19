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
      MODEL_STORE_LOCATION = aws_dynamodb_table.model_version.name

      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      FIREHOSE_OUTPUT_PATH  = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
      REGION                = var.environment_region
      LOGGING_LEVEL         = var.log_level
      ROOT_PATH             = ""
      MODELS_TTL_IN_SECONDS = var.models_client_caching_ttl_in_seconds
      ALLOW_EVENT_ID_OVERRIDE = var.allow_event_id_override
      KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = 20
      ACCOUNT_NAME          = data.terraform_remote_state.game_account.outputs.account_name
      ENVIRONMENT_NAME      = var.environment_name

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

  s3_bucket = data.terraform_remote_state.game_account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  s3_key     = aws_s3_object.bootstrap_lambda.key

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      GLUE_DATABASE_NAME    = aws_athena_database.telemetry.name
      REGION                = var.environment_region
#      LOGGING_LEVEL         = var.log_level
      LOGGING_LEVEL         = "DEBUG"
      EVENTS_PARTITIONED_PREFIX = var.output_prefix
    }
  }

  # partition_manager does not support concurrent executions (to make it so, we'd need to make it ignore
  # partition creation failures when partitions already exist)
  reserved_concurrent_executions = 1

  lifecycle {
    ignore_changes = [s3_key, layers]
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

resource "aws_cloudwatch_log_group" "glue_partition_manager_lambda" {
  name              = "/aws/lambda/${local.glue_partition_manager_function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

