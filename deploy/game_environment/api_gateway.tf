# We use API gateway v1 for API key support that v2 does not have

# Provides a way to specify settings for the API Gateway service per AWS account.
# Currently, it only supports one argument: cloudwatch_role_arn,
# which specifies the IAM role that API Gateway will assume to talk to other AWS services
resource "aws_api_gateway_account" "account" {
  cloudwatch_role_arn = data.terraform_remote_state.game_account.outputs.api_gateway_cloudwatch_role_arn
}

resource "aws_api_gateway_method_settings" "telemetry" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  stage_name  = aws_api_gateway_stage.telemetry.stage_name
  method_path = "*/*"

  settings {
    data_trace_enabled = true
    metrics_enabled    = true
    logging_level      = "INFO"
  }
}

resource "aws_api_gateway_rest_api" "telemetry" {
  name        = "${terraform.workspace}-telemetry_event_capture"
  description = "Event ingestion API ${terraform.workspace}"

  policy      = jsonencode({
    "Version": "2012-10-17",
    "Statement": [

        {
            "Effect": "Allow",
            "Principal": "*",
            "Action": "execute-api:Invoke",
            "Resource": "arn:aws:execute-api:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:*/*",
            "Condition": {
                "IpAddress": {
                    "aws:SourceIp": [for cidr in concat(values(var.phx_vpn_cidrs), [for ip in var.extra_whitelisted_ips: "${split("#", ip)[1]}/32"]): cidr]
                }
            }
        },

        {
            "Effect": "Allow",
            "Principal": "*",
            "Action": "execute-api:Invoke",
            "Resource": "arn:aws:execute-api:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:*/${var.api_stage_name}/*/v1*"
        },

        {
            "Effect": "Deny",
            "Principal": "*",
            "Action": "execute-api:Invoke",
            "Resource": "arn:aws:execute-api:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:*/${var.api_stage_name}/*/v1/model*",
            "Condition": {
              "NotIpAddress": {
                "aws:SourceIp": [for cidr in concat(values(var.phx_vpn_cidrs), [for ip in var.extra_whitelisted_ips: "${split("#", ip)[1]}/32"]): cidr]
              }
            }
        }
    ]
})

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}


# /docs

resource "aws_api_gateway_resource" "telemetry_docs" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  parent_id   = aws_api_gateway_rest_api.telemetry.root_resource_id
  path_part   = "{proxy+}"
}

resource "aws_api_gateway_method" "telemetry_docs_get" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_docs.id

  authorization = "NONE"
  api_key_required = false

  http_method = "GET"
}

resource "aws_api_gateway_integration" "telemetry_docs_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry.id
  resource_id             = aws_api_gateway_resource.telemetry_docs.id
  http_method             = aws_api_gateway_method.telemetry_docs_get.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_alias.telemetry.invoke_arn
  passthrough_behavior    = "WHEN_NO_MATCH"
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_docs" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_docs.id
  http_method = aws_api_gateway_method.telemetry_docs_get.http_method
  status_code = "200"
#  response_models     = {
#    "application/json" = "Empty"
#  }
}

resource "aws_api_gateway_integration_response" "telemetry_docs" {
  depends_on  = [aws_api_gateway_integration.telemetry_docs_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_docs.id
  http_method = aws_api_gateway_method.telemetry_docs_get.http_method
  status_code = aws_api_gateway_method_response.telemetry_docs.status_code

  response_templates = {
    "application/json" = ""
  }

  response_parameters = {
  }
}







# /v1/{proxy}
resource "aws_api_gateway_resource" "telemetry_v1" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  parent_id   = aws_api_gateway_rest_api.telemetry.root_resource_id
  path_part   = "v1"
}

resource "aws_api_gateway_resource" "telemetry_proxy" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  parent_id   = aws_api_gateway_resource.telemetry_v1.id
  path_part   = "{proxy+}"
}

resource "aws_api_gateway_method" "telemetry_proxy_any" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_proxy.id

  authorization = "NONE"
  api_key_required = true

  http_method = "ANY"
}

resource "aws_api_gateway_integration" "telemetry_proxy_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry.id
  resource_id             = aws_api_gateway_resource.telemetry_proxy.id
  http_method             = aws_api_gateway_method.telemetry_proxy_any.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_alias.telemetry.invoke_arn
  passthrough_behavior    = "WHEN_NO_MATCH"
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_proxy" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_proxy.id
  http_method = aws_api_gateway_method.telemetry_proxy_any.http_method
  status_code = "200"
#  response_models     = {
#    "application/json" = "Empty"
#  }
}

resource "aws_api_gateway_integration_response" "telemetry_proxy" {
  depends_on  = [aws_api_gateway_integration.telemetry_proxy_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_proxy.id
  http_method = aws_api_gateway_method.telemetry_proxy_any.http_method
  status_code = aws_api_gateway_method_response.telemetry_proxy.status_code

  response_templates = {
    "application/json" = ""
  }

  response_parameters = {
  }
}



resource "aws_api_gateway_method" "telemetry_root_get" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_rest_api.telemetry.root_resource_id

  authorization = "NONE"
  api_key_required = false

  http_method = "GET"
}

resource "aws_api_gateway_integration" "telemetry_root_integration" {
  rest_api_id             = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_rest_api.telemetry.root_resource_id
  http_method             = aws_api_gateway_method.telemetry_root_get.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_alias.telemetry.invoke_arn
  content_handling        = "CONVERT_TO_TEXT"
}

# The response of the method to the client request
resource "aws_api_gateway_method_response" "telemetry_root" {
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_rest_api.telemetry.root_resource_id
  http_method = aws_api_gateway_method.telemetry_root_get.http_method
  status_code = "200"
  response_models     = {
    "application/json" = "Empty"
  }
}

resource "aws_api_gateway_integration_response" "telemetry_root" {
  depends_on  = [aws_api_gateway_integration.telemetry_root_integration]
  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_rest_api.telemetry.root_resource_id
  http_method = aws_api_gateway_method.telemetry_root_get.http_method
  status_code = aws_api_gateway_method_response.telemetry_root.status_code

#  response_templates = {
#    "application/json" = <<EOF
#""
#EOF
#  }

  response_parameters = {
  }
}


module "root_post_405" {
  source = "../modules/api-gateway-mock-response"

  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_rest_api.telemetry.root_resource_id

  http_method = "POST"
  error_code  = 405
  error_message = "Method Not Allowed"
}

module "any_post_405" {
  source = "../modules/api-gateway-mock-response"

  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  resource_id = aws_api_gateway_resource.telemetry_docs.id

  http_method = "POST"
  error_code  = 405
  error_message = "Method Not Allowed"
}





resource "aws_api_gateway_deployment" "telemetry" {
  depends_on = [
    aws_api_gateway_method.telemetry_proxy_any,
    aws_api_gateway_integration.telemetry_root_integration,
  ]

  rest_api_id = aws_api_gateway_rest_api.telemetry.id
  stage_name  = ""
}

resource "aws_api_gateway_stage" "telemetry" {
  stage_name    = var.api_stage_name
  rest_api_id   = aws_api_gateway_deployment.telemetry.rest_api_id
  deployment_id = aws_api_gateway_deployment.telemetry.id

  cache_cluster_enabled = false
  cache_cluster_size    = 0.5

  lifecycle {
    ignore_changes = [deployment_id]
  }

  access_log_settings {
    # access log format must be single line
    format          = replace(file("${path.module}/log_format.json"), "\n", "")
    destination_arn = aws_cloudwatch_log_group.telemetry_api_access_logs.arn
  }

  xray_tracing_enabled  = true

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "telemetry_api_execution_logs" {
  name              = "API-Gateway-Execution-Logs_${aws_api_gateway_deployment.telemetry.rest_api_id}/${aws_api_gateway_stage.telemetry.stage_name}"
  retention_in_days = 30
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_group" "telemetry_api_access_logs" {
  name              = "/aws/api_gateway/${terraform.workspace}-telemetry_api_access_logs-${aws_api_gateway_deployment.telemetry.rest_api_id}"
  retention_in_days = 30
  kms_key_id        = aws_kms_alias.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

locals {
  total_metric_name = "${terraform.workspace}-telemetry_api_access_logs_all"
}

resource "aws_cloudwatch_log_metric_filter" "telemetry_api_access_logs_all" {
  name           = local.total_metric_name
  pattern        = "{ ($.path = \"*/events\") }"
  log_group_name = aws_cloudwatch_log_group.telemetry_api_access_logs.name

  metric_transformation {
    name      = local.total_metric_name
    namespace = "LogMetrics"
    value     = "1"
  }
}

resource "aws_api_gateway_usage_plan" "telemetry" {
  name        = "${terraform.workspace}-telemetry"
  description = "Default usage plan for telemetry"

  # https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-request-throttling.html
#  throttle_settings {
#    // per second
#    burst_limit = 10
#    rate_limit  = 10
#  }

  api_stages {
    api_id = aws_api_gateway_rest_api.telemetry.id
    stage  = aws_api_gateway_stage.telemetry.stage_name
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_usage_plan_key" "telemetry" {
  key_id        = aws_api_gateway_api_key.telemetry.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.telemetry.id
}

resource "aws_api_gateway_api_key" "telemetry" {
  name = "${terraform.workspace}-telemetry"
  description = "Default key to access Telemetry API"
  value = length(var.explicit_api_key) == 0 ? null : var.explicit_api_key

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_api_gateway_usage_plan_key" "github_actions" {
  key_id        = aws_api_gateway_api_key.github_actions.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.telemetry.id
}

resource "aws_api_gateway_api_key" "github_actions" {
  name = "${terraform.workspace}-github_actions"
  description = "Key for Github actions"

  tags = {
    tf_workspace = terraform.workspace
  }
}


resource "aws_api_gateway_gateway_response" "missing_authentication_token" {
  rest_api_id   = aws_api_gateway_rest_api.telemetry.id
  status_code   = "403"
  response_type = "MISSING_AUTHENTICATION_TOKEN"

  response_templates = {
    "application/json" = "{\"message\":$context.error.messageString, \"hint\":\"The HTTP method or resources may not be supported.\"}"
  }

  response_parameters = {
    "gatewayresponse.header.Authorization" = "'Basic'"
  }
}
