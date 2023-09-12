resource "aws_cloudwatch_dashboard" "app_versions" {
  dashboard_name = "deployed-application-versions"

  dashboard_body = jsonencode(
    {
      "widgets" : [
        {
          "height" : 35,
          "width" : 24,
          "y" : 6,
          "x" : 0,
          "type" : "custom",
          "properties" : {
            "endpoint" : aws_lambda_function.app_versions_cloudwatch_widget.arn,
            "updateOn" : {
              "refresh" : true,
              "resize" : true,
              "timeRange" : true
            },
            "params" : {}
          }
        },
        {
          height     = 6
          properties = {
            markdown = <<-EOT
              # Deployed app versions


              Column | Description
              ----|-----
              Feature flags | List of features enabled in Terraform for environment
              Ingest App | Details about last deployment of Ingest Application, manually or through GH action
              Processing App | Details about last deployment of Processing Application, manually or through GH action
              Terraform resource | Details about last manual provisioning of resources with Terraform

          EOT
          }
          type  = "text"
          width = 24
          x     = 0
          y     = 0
        },
      ]
    }
  )
}


# We monitor Firehose delivery through logs presence in Firehose's Destination error logs
resource "aws_cloudwatch_metric_alarm" "wafrulesdb_firehose_destination_error_logs" {
  alarm_name = "Ops wafrulesdb_firehose_destination_error_logs"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace           = "AWS/Logs"
  metric_name         = "IncomingLogEvents"
  dimensions = {
    LogGroupName = aws_cloudwatch_log_group.wafrulesdb.name
  }

  period              = 300
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "WAF rule DB Firehose had issues delivering data to S3. Data that could not be saved will be stored in S3 error prefix in the same bucket"
  treat_missing_data  = "notBreaching"

  alarm_actions = [awscc_ssmincidents_response_plan.organization_ops_monitoring_failure_response_plan.arn]

  tags = {
    application = "hydra-telemetry-aws-operations"
  }
}

resource "aws_cloudwatch_log_group" "wafrulesdb_firehose" {
  name              = "/aws/kinesisfirehose/wafrulesdb_firehose"
  retention_in_days = 30
  kms_key_id = aws_kms_alias.cloudwatch_log_group.arn
}

# We can improve monitoring, see "Best Practices with CloudWatch Alarms" section in
# https://docs.aws.amazon.com/firehose/latest/dev/monitoring-with-cloudwatch-metrics.html
resource "aws_cloudwatch_metric_alarm" "wafrulesdb_firehose_throttled_records" {
  alarm_name = "Ops wafrulesdb_firehose_throttled_records"

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1

  namespace           = "AWS/Firehose"
  metric_name         = "ThrottledRecords"
  dimensions = {
    DeliveryStreamName = aws_kinesis_firehose_delivery_stream.wafrulesdb.name
  }

  period              = 300
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "WAF rule DB Firehose throttled records"
  treat_missing_data  = "notBreaching"

  alarm_actions = [awscc_ssmincidents_response_plan.organization_ops_monitoring_failure_response_plan.arn]

  tags = {
    application = "hydra-telemetry-aws-operations"
  }
}
