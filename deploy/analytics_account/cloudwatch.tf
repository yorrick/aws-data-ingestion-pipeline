
resource "aws_cloudwatch_event_rule" "iam_create_user_event" {

  name        = "quicksight_user_events"
  description = "CloudWatch Event rule for QuickSight login events"

  event_pattern = jsonencode(
  {
    "detail": {
      "additionalEventData": {
        "LoginTo": ["https://quicksight.aws.amazon.com"]
      }
    },
    "source": ["aws.signin"]
  }

  )
}

resource "aws_cloudwatch_event_target" "lambda_target" {

  rule      = aws_cloudwatch_event_rule.iam_create_user_event.name
  arn       = aws_lambda_function.lambda.arn
  target_id = aws_lambda_function.lambda.id
}
