data "aws_region" "current" {}
data "aws_region" "backup" {
  provider = aws.backup
}

data "archive_file" "ops_dashboard" {
  type             = "zip"
  source_dir      = "../../ops_dashboard"
  output_file_mode = "0666"
  output_path      = "../tmp/ops_dashboard_bootstrap_lambda.zip"
}

## resource to bootstrap lambda definition, real lambda def will be uploaded using our packaging script
resource "aws_s3_object" "bootstrap_lambda" {
  bucket = module.us-east-1_telemetry_artifacts.bucket_name
  key    = "artifacts/ops_dashboard.zip"
  source = "../tmp/ops_dashboard_bootstrap_lambda.zip"

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  app_versions_cloudwatch_widget_function_name = "app_versions_cloudwatch_widget"
}

resource "aws_lambda_function" "app_versions_cloudwatch_widget" {
  function_name = local.app_versions_cloudwatch_widget_function_name
  runtime       = "python3.9"
  role          = aws_iam_role.app_versions_cloudwatch_widget.arn
  description   = "Fetches SSM Parameter Store values and returns them as a JSON object"

  memory_size = 128
  timeout     = 30
  handler     = "ops.app_versions_cloudwatch_widget.lambda_handler"
  publish     = true

  s3_bucket = module.us-east-1_telemetry_artifacts.bucket_name
  s3_key     = aws_s3_object.bootstrap_lambda.key

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      REGION                      = var.terraform_backend_region
      LOGGING_LEVEL               = var.log_level
      MASTER_ACCOUNT_SECRET_ARN   = local.master_account_secret_arn
      PRODUCT_ACCOUNTS_ENVIRONMENTS_SECRET_ARN   = var.product_accounts_environments_secret_arn
      PRODUCT_ACCOUNTS_TERRAFORM_INFO_SECRET_ARN = var.product_accounts_terraform_info_secret_arn
      PRODUCT_ACCOUNTS_INGEST_APP_INFO_SECRET_ARN = var.product_accounts_ingest_app_info_secret_arn
      PRODUCT_ACCOUNTS_PROCESSING_APP_INFO_SECRET_ARN = var.product_accounts_processing_app_info_secret_arn
    }
  }

  lifecycle {
    ignore_changes = [s3_key, layers]
  }

  depends_on = [
    aws_cloudwatch_log_group.app_versions_cloudwatch_widget_lambda
  ]
}

resource "aws_cloudwatch_log_group" "app_versions_cloudwatch_widget_lambda" {
  name              = "/aws/lambda/${local.app_versions_cloudwatch_widget_function_name}"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn
}

