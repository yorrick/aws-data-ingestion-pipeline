resource "aws_cloudwatch_metric_alarm" "waf_blocked_requests" {
  for_each = toset(var.supported_environment_regions)

  alarm_name        = "${var.account_name}-telemetry_api_waf_blocked_requests"
  alarm_description = "${var.account_name} WAF blocked some requests. See details in Athena in Operation account where all WAF logs are consolidated"

  comparison_operator = "GreaterThanUpperThreshold"
  evaluation_periods  = 1
#  metric_name         = "BlockedRequests"
#  namespace           = "AWS/WAFV2"
#  period              = 60
  datapoints_to_alarm = 1

  threshold_metric_id = "anomaly_detection_band"

  metric_query {
    id          = "blocked_requests"
    return_data = true

    metric {
      dimensions = {
        Region = each.value
        Rule   = "ALL"
        WebACL = data.external.telemetry_api_acl_name.result.Name
      }
      metric_name = "BlockedRequests"
      namespace   = "AWS/WAFV2"
      period      = 3600
      stat        = "Sum"
    }
  }
  metric_query {
    expression  = "ANOMALY_DETECTION_BAND(blocked_requests, ${var.waf_blocked_requests_anomaly_detection_band_width})"
    id          = "anomaly_detection_band"
    label       = "BlockedRequests (expected)"
    return_data = true
  }

  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  alarm_actions = contains(keys(local.data_loss_response_plan_arn), var.response_plan_type) ? [local.data_loss_response_plan_arn[var.response_plan_type]] : []

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

locals {
  response_plan_types = ["internal", "phoenix_facing", "client_facing"]

  data_loss_response_plan_arn = {
      for response_plan_type in local.response_plan_types:
      response_plan_type => "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/${response_plan_type}-data-loss-response-plan"
    }
}

# the aws_wafv2_web_acl data source does not support searching by name prefix so we use an external data source
data "external" "telemetry_api_acl_name" {
  program = [
    "sh", "-c",
    "aws wafv2 list-web-acls --scope REGIONAL --query 'WebACLs[?starts_with(Name, `FMManagedWebACLV2-telemetry_api-`) == `true`] | [0]'"
  ]
}
