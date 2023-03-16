resource "aws_cloudwatch_event_rule" "rule" {
  name        = var.resources_name
  event_pattern = var.event_pattern
}

resource "aws_cloudwatch_event_target" "log_group" {
  rule      = aws_cloudwatch_event_rule.rule.name
  arn       = aws_cloudwatch_log_group.log_group.arn
}

resource "aws_cloudwatch_log_group" "log_group" {
  name              = "/eventbridge/${var.resources_name}"
  retention_in_days = 60
  kms_key_id        = var.kms_key_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_resource_policy" "policy" {
  policy_document = data.aws_iam_policy_document.policy.json
  policy_name     = "${var.resources_name}-allow-eventbridge-to-write-logs"
}

data "aws_iam_policy_document" "policy" {
  statement {
    effect = "Allow"
    actions = [
      "logs:CreateLogStream"
    ]

    resources = [
      "${aws_cloudwatch_log_group.log_group.arn}:*"
    ]

    principals {
      type = "Service"
      identifiers = [
        "events.amazonaws.com"
      ]
    }
  }
  statement {
    effect = "Allow"
    actions = [
      "logs:PutLogEvents"
    ]

    resources = [
      "${aws_cloudwatch_log_group.log_group.arn}:*:*"
    ]

    principals {
      type = "Service"
      identifiers = [
        "events.amazonaws.com"
      ]
    }

    condition {
      test     = "ArnEquals"
      values   = [aws_cloudwatch_event_rule.rule.arn]
      variable = "aws:SourceArn"
    }
  }
}

resource "aws_cloudwatch_log_metric_filter" "log_filter" {
  count          = var.failure_log_filter_pattern == "" ? 0 : 1
  name           = var.resources_name
  pattern        = var.failure_log_filter_pattern
  log_group_name = aws_cloudwatch_log_group.log_group.name

  metric_transformation {
    name      = var.metric_name
    namespace = var.metric_namespace
    value     = 1
    dimensions = var.dimensions
  }
}

