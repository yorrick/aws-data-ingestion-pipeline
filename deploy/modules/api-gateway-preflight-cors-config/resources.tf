resource "aws_api_gateway_method" "options_method" {
  rest_api_id   = var.api_id
  resource_id   = var.resource_id

  authorization = "NONE"
  api_key_required = false

  http_method   = "OPTIONS"
}

resource "aws_api_gateway_method_response" "options_200" {
  rest_api_id = var.api_id
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.options_method.http_method
  status_code = "200"

  response_models = {
    "application/json" = "Empty"
  }

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true,
    "method.response.header.Access-Control-Allow-Methods" = true,
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
  depends_on = [aws_api_gateway_method.options_method]
}

resource "aws_api_gateway_integration" "options_integration" {
  rest_api_id = var.api_id
  resource_id = var.resource_id
  http_method = aws_api_gateway_method.options_method.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = jsonencode({statusCode = 200})
  }

  depends_on  = [aws_api_gateway_method.options_method]
}

resource "aws_api_gateway_integration_response" "options_integration_response" {
  rest_api_id         = var.api_id
  resource_id         = var.resource_id
  http_method         = aws_api_gateway_method.options_method.http_method
  status_code         = aws_api_gateway_method_response.options_200.status_code

  response_templates  = {
    "application/json" = jsonencode("OK")
  }

  response_parameters = {
    # TODO define those values in a global var
    "method.response.header.Access-Control-Allow-Headers" = "'Content-Type,X-Api-Key'",
    "method.response.header.Access-Control-Allow-Methods" = "'*'",
    # TODO add domain name?
    "method.response.header.Access-Control-Allow-Origin"  = "'*'"
  }
  depends_on = [aws_api_gateway_method_response.options_200]
}