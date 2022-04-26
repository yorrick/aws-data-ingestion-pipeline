data "aws_region" "current" {}

#data "archive_file" "telemetry_poc" {
#  type             = "zip"
#  source_dir      = "../../src"
#  output_file_mode = "0666"
#  output_path      = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"
#}
#
## resource to bootstrap lambda definition, real lambda def will be uploaded using our packaging script
#resource "aws_s3_object" "bootstrap_lambda" {
#  bucket = data.terraform_remote_state.game-account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
#  key    = "artifacts/${terraform.workspace}-lambda.zip"
#  source = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"
#
#  tags = {
#    tf_workspace = terraform.workspace
#  }
#}

locals {
  function_name = "${terraform.workspace}-telemetry-poc"
}

resource "aws_lambda_layer_version" "telemetry_poc_libs" {
  s3_bucket  = data.terraform_remote_state.game-account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  # hardcoded, meant to be updated externally
  s3_key     = "artifacts/d1ff158f997862c71d60a25cd49666ec71d71ce834cfc70c84dab526a91b346c-libs.zip"
  layer_name = "${terraform.workspace}-telemetry_poc_libs"

  compatible_runtimes = ["python3.9"]

  lifecycle {
    ignore_changes = [filename]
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

  s3_bucket = data.terraform_remote_state.game-account.outputs.telemetry_artifacts_buckets[data.aws_region.current.name]
  # hardcoded, meant to be updated externally
  s3_key    = "b023336ced14fa55294486a18abef72e57e1931a.zip"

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
      REGION                = var.pipeline_region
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
  # update packing script when changing this value
  name             = "prod"
}

resource "aws_cloudwatch_log_group" "telemetry_poc_lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}
