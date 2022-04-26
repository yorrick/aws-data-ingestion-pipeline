# We use API gateway v1 for API key support that v2 does not have

# Provides a way to specify settings for the API Gateway service per AWS account.
# Currently, it only supports one argument: cloudwatch_role_arn,
# which specifies the IAM role that API Gateway will assume to talk to other AWS services
resource "aws_api_gateway_account" "account" {
  cloudwatch_role_arn = data.terraform_remote_state.game-account.outputs.api_gateway_cloudwatch_role_arn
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
  name        = "${terraform.workspace}-telemetry_event_capture"
  description = "Event ingestion POC"

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_resource" "telemetry_poc_proxy" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  parent_id   = aws_api_gateway_rest_api.telemetry_poc.root_resource_id
  path_part   = "{proxy+}"
}

resource "aws_api_gateway_method" "telemetry_poc_proxy_any" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id

  authorization = "NONE"
  api_key_required = true

  http_method = "ANY"
}

resource "aws_api_gateway_integration" "telemetry_poc_proxy_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id             = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method             = aws_api_gateway_method.telemetry_poc_proxy_any.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_alias.telemetry_poc.invoke_arn
  passthrough_behavior    = "WHEN_NO_MATCH"
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_poc_proxy" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method = aws_api_gateway_method.telemetry_poc_proxy_any.http_method
  status_code = "200"
#  response_models     = {
#    "application/json" = "Empty"
#  }
}

resource "aws_api_gateway_integration_response" "telemetry_poc_proxy" {
  depends_on  = [aws_api_gateway_integration.telemetry_poc_proxy_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_resource.telemetry_poc_proxy.id
  http_method = aws_api_gateway_method.telemetry_poc_proxy_any.http_method
  status_code = aws_api_gateway_method_response.telemetry_poc_proxy.status_code

  response_templates = {
    "application/json" = ""
  }

  response_parameters = {
  }
}



resource "aws_api_gateway_method" "telemetry_poc_root_any" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_rest_api.telemetry_poc.root_resource_id

  authorization = "NONE"
  api_key_required = true

  http_method = "ANY"
}

resource "aws_api_gateway_integration" "telemetry_poc_root_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_rest_api.telemetry_poc.root_resource_id
  http_method             = aws_api_gateway_method.telemetry_poc_root_any.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_alias.telemetry_poc.invoke_arn
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_poc_root" {
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_rest_api.telemetry_poc.root_resource_id
  http_method = aws_api_gateway_method.telemetry_poc_root_any.http_method
  status_code = "200"
  response_models     = {
    "application/json" = "Empty"
  }
}

resource "aws_api_gateway_integration_response" "telemetry_poc_root" {
  depends_on  = [aws_api_gateway_integration.telemetry_poc_root_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry_poc.id
  resource_id = aws_api_gateway_rest_api.telemetry_poc.root_resource_id
  http_method = aws_api_gateway_method.telemetry_poc_root_any.http_method
  status_code = aws_api_gateway_method_response.telemetry_poc_root.status_code

#  response_templates = {
#    "application/json" = <<EOF
#""
#EOF
#  }

  response_parameters = {
  }
}





resource "aws_api_gateway_deployment" "telemetry_poc" {
  depends_on = [
    aws_api_gateway_method.telemetry_poc_proxy_any,
    aws_api_gateway_integration.telemetry_poc_root_integration,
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

  xray_tracing_enabled  = true

  tags = {
    tf_workspace = terraform.workspace
  }
}



resource "aws_api_gateway_usage_plan" "telemetry_poc" {
  name        = "${terraform.workspace}-telemetry_poc"
  description = "Default usage plan for telemetry_poc"

  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-request-throttling.html
#  throttle_settings {
#    // per second
#    burst_limit = 10
#    rate_limit  = 10
#  }

  api_stages {
    api_id = aws_api_gateway_rest_api.telemetry_poc.id
    stage  = aws_api_gateway_stage.telemetry_poc.stage_name
  }


  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_usage_plan_key" "telemetry_poc" {
  key_id        = aws_api_gateway_api_key.telemetry_poc.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.telemetry_poc.id
}

resource "aws_api_gateway_api_key" "telemetry_poc" {
  name = "${terraform.workspace}-telemetry_poc"
  description = "Default key to access POC API"

  tags = {
    tf_workspace = terraform.workspace
  }
}