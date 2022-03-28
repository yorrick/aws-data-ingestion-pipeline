data "archive_file" "telemetry_poc" {
  type             = "zip"
  source_dir      = "../src"
  output_file_mode = "0666"
  output_path      = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"
}

# resource to bootstrap lambda definition, real lambda def will be uploaded using our packaging script
resource "aws_s3_object" "bootstrap_lambda" {
  bucket = data.terraform_remote_state.deploy-account.outputs.telemetry_artifacts_bucket
  key    = "artifacts/${terraform.workspace}-lambda.zip"
  source = "../tmp/${terraform.workspace}-bootstrap_lambda.zip"

  tags = {
    tf_workspace = terraform.workspace
  }
}


resource "aws_lambda_function" "telemetry_poc" {
  function_name = "${terraform.workspace}-telemetry-poc"
  runtime       = "python3.9"
  role          = aws_iam_role.telemetry_poc_lambda.arn

  memory_size = 128
  timeout     = 30
  handler     = "api.main.handler"

  s3_bucket = aws_s3_object.bootstrap_lambda.bucket
  s3_key    = aws_s3_object.bootstrap_lambda.key

  environment {
    variables = {
      FIREHOSE_STREAM_NAME = aws_kinesis_firehose_delivery_stream.telemetry_poc.name
      MODEL_STORE_LOCATION = "s3://${aws_s3_bucket.telemetry_poc.bucket}/models/"
      GLUE_DATABASE_NAME = aws_athena_database.telemetry_poc.name
      FIREHOSE_OUTPUT_PATH = "s3://${aws_s3_bucket.telemetry_poc.bucket}/${var.output_prefix}/"
      REGION = var.region
    }
  }

  lifecycle {
    # lambda code is update using bash script for now
    ignore_changes = [s3_key]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}
