resource "aws_cloudwatch_metric_alarm" "lambda_concurrent_execution_quota_almost_exceeded" {
  alarm_name          = "${var.account_name}-lambda_concurrent_execution_quota_almost_exceeded"
  alarm_description   = "${var.account_name} Concurrent Lambda Execution Quota Almost Exceeded"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  threshold   = 80

  insufficient_data_actions = []
  treat_missing_data        = "notBreaching"

  metric_query {
    expression  = "(usage_data/SERVICE_QUOTA(usage_data))*100"
    id          = "pct_utilization"
    label       = "% Utilization"
    return_data = true
  }

  metric_query {
    id          = "usage_data"

    metric {
      namespace   = "AWS/Lambda"
      metric_name = "ConcurrentExecutions"
      period      = 300
      stat        = "Maximum"
    }
  }

  alarm_actions = var.account_type == "prod" ? [local.prod_service_degradation_response_plan_arn] : [local.dev_service_degradation_response_plan_arn]

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}