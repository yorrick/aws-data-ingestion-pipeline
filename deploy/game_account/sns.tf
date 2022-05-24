
resource "aws_sns_topic" "telemetry_api_alarms" {
  name         = "${var.account_name}-telemetry_api_alarms"
  display_name = "${var.account_name}-telemetry_api_alarms"
}

resource "aws_sns_topic_policy" "telemetry_api_alarms" {
  arn = aws_sns_topic.telemetry_api_alarms.arn

  policy = data.aws_iam_policy_document.telemetry_api_alarms.json
}

data "aws_iam_policy_document" "telemetry_api_alarms" {
  policy_id = "telemetry_api_alarms_Allow_Publish_Alarms"

  statement {
    actions = [
      "sns:Publish"
    ]
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }

    resources = [
      aws_sns_topic.telemetry_api_alarms.arn,
    ]

    sid = "telemetry_api_alarms_Allow_Publish_Alarms"
  }
}
