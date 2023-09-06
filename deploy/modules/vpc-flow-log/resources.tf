variable "vpc_id" {
  description = "Id of VPC"
  type = string
}

variable "resource_prefix" {
  description = "Prefix for all resources"
  type = string
}

variable "tags" {
  description = "Tags for all resources"
  type = map(string)
}

resource "aws_flow_log" "flow_log" {
  iam_role_arn    = aws_iam_role.main_log_flow.arn
  log_destination = aws_cloudwatch_log_group.log_flow.arn
  traffic_type    = "REJECT"
  vpc_id          = var.vpc_id

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "log_flow" {
  name = "/vpc/${var.resource_prefix}_log_flow"
  retention_in_days = 30

  tags = var.tags
}

data "aws_iam_policy_document" "log_flow_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "main_log_flow" {
  name               = "${var.resource_prefix}_log_flow"
  assume_role_policy = data.aws_iam_policy_document.log_flow_assume_role.json

  tags = var.tags
}

data "aws_iam_policy_document" "log_flow" {
  statement {
    effect = "Allow"

    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams",
    ]

    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "log_flow" {
  name   = "${var.resource_prefix}_log_flow"
  role   = aws_iam_role.main_log_flow.id
  policy = data.aws_iam_policy_document.log_flow.json
}
