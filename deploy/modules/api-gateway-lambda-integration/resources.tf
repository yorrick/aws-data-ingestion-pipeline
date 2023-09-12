resource "aws_api_gateway_method" "method" {
  rest_api_id = var.api_id
  resource_id = var.resource_id

  authorization = "NONE"
  api_key_required = true

  http_method = var.http_method
}

resource "aws_api_gateway_integration" "integration" {
  rest_api_id             = var.api_id
  resource_id             = var.resource_id
  http_method             = aws_api_gateway_method.method.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = var.lambda_invoke_arn
  passthrough_behavior    = "WHEN_NO_MATCH"
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "method_response" {
  rest_api_id = var.api_id
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.method.http_method
  status_code = "200"

#  response_models     = {
#    "application/json" = "Empty"
#  }

  response_parameters = {}
}

resource "aws_api_gateway_integration_response" "integration_response" {
  depends_on  = [aws_api_gateway_integration.integration]
  rest_api_id = var.api_id
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.method.http_method
  status_code = aws_api_gateway_method_response.method_response.status_code

  response_templates = {
    "application/json" = ""
  }

  response_parameters = {}
}

