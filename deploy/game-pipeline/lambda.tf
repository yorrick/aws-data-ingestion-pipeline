data "archive_file" "telemetry_poc" {
  type             = "zip"
  source_dir      = "../../src"
  output_file_mode = "0666"
  output_path      = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"
}

# resource to bootstrap lambda definition, real lambda def will be uploaded using our packaging script
resource "aws_s3_object" "bootstrap_lambda" {
  bucket = data.terraform_remote_state.game-account.outputs.telemetry_artifacts_bucket
  key    = "artifacts/${terraform.workspace}-lambda.zip"
  source = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  function_name = "${terraform.workspace}-telemetry-poc"
}

resource "aws_lambda_layer_version" "telemetry_poc_libs" {
  s3_bucket  = aws_s3_object.bootstrap_lambda.bucket
  s3_key     = aws_s3_object.bootstrap_lambda.key
  layer_name = "${terraform.workspace}-telemetry_poc_libs"

  compatible_runtimes = ["python3.9"]

  lifecycle {
    ignore_changes = [s3_key]
  }
}

resource "aws_lambda_function" "telemetry_poc" {
  function_name = local.function_name
  runtime       = "python3.9"
  role          = aws_iam_role.telemetry_poc_lambda.arn
  description   = "Ingest API backend for ${terraform.workspace}"

  memory_size = 256
  timeout     = 30
  handler     = "api.main.handler"
  publish     = true

  s3_bucket = aws_s3_object.bootstrap_lambda.bucket
  s3_key    = aws_s3_object.bootstrap_lambda.key

  layers = [
    aws_lambda_layer_version.telemetry_poc_libs.arn
  ]

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      KINESIS_STREAM_NAME   = aws_kinesis_stream.telemetry_poc.name
      MODEL_STORE_LOCATION  = "s3://${aws_s3_bucket.telemetry_poc.bucket}/models/"
      GLUE_DATABASE_NAME    = aws_athena_database.telemetry_poc.name
      FIREHOSE_OUTPUT_PATH  = "s3://${aws_s3_bucket.telemetry_poc.bucket}/${var.output_prefix}/"
      REGION                = var.region
      LOGGING_LEVEL         = var.log_level
      MODELS_TTL_IN_SECONDS = 60
      KINESIS_RETRIES_STOP_AFTER_IN_SECONDS = 20
    }
  }

  reserved_concurrent_executions = var.lambda_reserved_concurrent_executions

  lifecycle {
    # lambda code is updated using bash script for now
    ignore_changes = [s3_key, layers]
  }

  tags = {
    Name = terraform.workspace
    tf_workspace = terraform.workspace
  }

  depends_on = [
    aws_cloudwatch_log_group.telemetry_poc_lambda
  ]

  vpc_config {
    subnet_ids         = [
      aws_subnet.private_without_internet_access_a.id,
      aws_subnet.private_without_internet_access_b.id,
      aws_subnet.private_without_internet_access_d.id
    ]
    security_group_ids = [
      aws_security_group.lambda_sg.id
    ]
  }
}

resource "aws_lambda_alias" "telemetry_poc" {
  function_name    = aws_lambda_function.telemetry_poc.function_name
  function_version = aws_lambda_function.telemetry_poc.version
  name             = var.lambda_alias_name

  lifecycle {
    ignore_changes = [function_version]
  }
}

resource "aws_lambda_provisioned_concurrency_config" "telemetry_poc" {
  count                             = var.lambda_provisioned_concurrent_executions == 0 ? 0 : 1
  function_name                     = aws_lambda_function.telemetry_poc.function_name
  provisioned_concurrent_executions = var.lambda_provisioned_concurrent_executions
  qualifier                         = aws_lambda_function.telemetry_poc.version

  lifecycle {
    ignore_changes = [qualifier]
  }
}

resource "aws_cloudwatch_log_group" "telemetry_poc_lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}
