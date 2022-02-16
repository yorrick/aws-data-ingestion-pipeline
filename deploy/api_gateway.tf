resource "aws_api_gateway_account" "telemetry_poc" {
  cloudwatch_role_arn = aws_iam_role.telemetry_poc_api_logging.arn
}

resource "aws_api_gateway_method_settings" "telemetry_poc" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  stage_name  = aws_api_gateway_stage.telemetry_poc.stage_name
  method_path = "*/*"

  settings {
    data_trace_enabled = true
    metrics_enabled    = true
    logging_level      = "INFO"
  }
}

resource "aws_api_gateway_rest_api" "telemetry_poc" {
  name        = "telemetry_poc"
  description = "Event ingestion POC"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

resource "aws_api_gateway_resource" "telemetry_poc_proxy" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  parent_id   = aws_api_gateway_rest_api.telemetry_poc.root_resource_id
  path_part   = "{proxy+}"
}

resource "aws_api_gateway_method" "telemetry_poc_any" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id

  # TODO add API keys
  authorization = "NONE"

  http_method = "ANY"
}

resource "aws_api_gateway_integration" "telemetry_poc_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id             = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method             = aws_api_gateway_method.telemetry_poc_any.http_method
  integration_http_method = "ANY" # Lambdas can only be invoked through POST
  type                    = "AWS_PROXY"
  uri                     = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/${aws_lambda_function.telemetry_poc.arn}/invocations"
  credentials             = aws_iam_role.telemetry_poc_api.arn
}

resource "aws_api_gateway_deployment" "telemetry_poc" {
  depends_on = [
    aws_api_gateway_integration.telemetry_poc_integration,
    aws_api_gateway_method.telemetry_poc_any,
    aws_api_gateway_resource.telemetry_poc_proxy
  ]

  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  stage_name  = ""
}

resource "aws_api_gateway_stage" "telemetry_poc" {
  stage_name    = "prod"
  rest_api_id   = aws_api_gateway_deployment.telemetry_poc.rest_api_id
  deployment_id = aws_api_gateway_deployment.telemetry_poc.id

  lifecycle {
    ignore_changes = [deployment_id]
  }
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_poc" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method = aws_api_gateway_method.telemetry_poc_any.http_method
  status_code = "200"

  response_models     = {
    "application/json" = "Empty"
  }
}

resource "aws_api_gateway_integration_response" "telemetry_poc" {
  depends_on  = [aws_api_gateway_integration.telemetry_poc_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method = aws_api_gateway_method.telemetry_poc_any.http_method
  status_code = aws_api_gateway_method_response.telemetry_poc.status_code

  response_templates = {
    "application/json" = <<EOF
""
EOF
  }

  response_parameters = {

  }
}
