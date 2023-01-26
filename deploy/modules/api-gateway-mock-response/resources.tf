
resource "aws_api_gateway_method" "default" {
  rest_api_id = var.rest_api_id
  resource_id = var.resource_id

  authorization = "NONE"
  api_key_required = var.api_key_required

  http_method = var.http_method
}

resource "aws_api_gateway_integration" "default" {
  rest_api_id             = var.rest_api_id
  resource_id             = var.resource_id
  http_method             = aws_api_gateway_method.default.http_method
  type                    = "MOCK"

  request_templates = {
    "application/json" = jsonencode({statusCode = var.error_code})
  }
}

resource "aws_api_gateway_method_response" "default" {
  rest_api_id = var.rest_api_id
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.default.http_method
  status_code = 405
}

resource "aws_api_gateway_integration_response" "default" {
  rest_api_id = var.rest_api_id
  depends_on  = [aws_api_gateway_integration.default]
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.default.http_method
  status_code = aws_api_gateway_method_response.default.status_code

  response_templates  = {
    "application/json" = jsonencode({message = var.error_message})
  }
}
