resource "aws_servicequotas_service_quota" "concurrent_lambda_executions_quota" {
  quota_code   = "L-B99A9384"
  service_code = "lambda"
  value        = var.concurrent_lambda_executions_quota
}
