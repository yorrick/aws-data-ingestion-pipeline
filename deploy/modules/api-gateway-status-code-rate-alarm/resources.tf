
locals {
  http_status_metric_name = "${var.alarm_prefix}-api_access_logs_${var.http_status}"
  combined_alarm_definition = <<RULE
    ALARM(${aws_cloudwatch_metric_alarm.rate.alarm_name}) AND
    NOT ALARM(${aws_cloudwatch_metric_alarm.too_few_data_points.alarm_name})
RULE
}

resource "aws_cloudwatch_composite_alarm" "default" {
  alarm_name        = var.alarm_name
  alarm_description = var.alarm_description

  alarm_actions = var.response_plan_arns
  alarm_rule = trimspace(replace(local.combined_alarm_definition, "/\n+/", " "))

  tags = var.tags

  depends_on = [aws_cloudwatch_metric_alarm.rate, aws_cloudwatch_metric_alarm.too_few_data_points]
}

resource "aws_cloudwatch_metric_alarm" "too_few_data_points" {
  alarm_name = "${var.alarm_name}-too_few_data_points"

  comparison_operator       = "LessThanThreshold"
  evaluation_periods        = var.evaluation_periods
  threshold                 = var.min_sample_size
  treat_missing_data        = "notBreaching"

  metric_query {
    id = "total"

    metric {
      metric_name = var.total_metric_name
      namespace   = "LogMetrics"
      period      = var.period
      stat        = "Sum"
    }

    return_data = "true"
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "rate" {
  alarm_name = "${var.alarm_name}-rate"

  comparison_operator       = "GreaterThanThreshold"
  evaluation_periods        = var.evaluation_periods
  threshold                 = var.allowed_rate
  treat_missing_data        = "notBreaching"

  metric_query {
    id          = "api_access_logs_${var.http_status}_rate"
    expression  = "(total_${var.http_status} / total) * 100"
    label       = "${var.http_status} Rate"
    return_data = "true"
  }

  # no dimension for this alarm, since it is based on a custom metric
  metric_query {
    id = "total_${var.http_status}"

    metric {
      metric_name = aws_cloudwatch_log_metric_filter.status.name
      namespace   = "LogMetrics"
      period      = var.period
      stat        = "Sum"
    }
  }

  # no dimension for this alarm, since it is based on a custom metric
  metric_query {
    id = "total"

    metric {
      metric_name = var.total_metric_name
      namespace   = "LogMetrics"
      period      = var.period
      stat        = "Sum"
    }
  }

  tags = var.tags
}

resource "aws_cloudwatch_log_metric_filter" "status" {
  name           = local.http_status_metric_name
  pattern        = "{ ($.status = \"${var.http_status}\") && ($.path = \"*/events\") }"
  log_group_name = var.log_group_name

  metric_transformation {
    name      = local.http_status_metric_name
    namespace = "LogMetrics"
    value     = "1"
  }
}
