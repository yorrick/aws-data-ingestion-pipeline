resource "aws_iam_role" "telemetry_poc_lambda" {
  name               = "telemetry_poc_lambda"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "firehose_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonKinesisFirehoseFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role_policy_attachment" "kinesis_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonKinesisFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role_policy_attachment" "cloudwatch_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role" "telemetry_poc_api" {
  name               = "telemetry_poc_api"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "states.us-east-1.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    },
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "apigateway.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF

}

resource "aws_iam_role_policy_attachment" "cloudwatch_telemetry_poc_api" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.telemetry_poc_api.name
}

resource "aws_iam_role_policy_attachment" "lambda_telemetry_poc_api" {
  policy_arn = "arn:aws:iam::aws:policy/AWSLambda_FullAccess"
  role       = aws_iam_role.telemetry_poc_api.name
}

resource "aws_iam_role" "telemetry_poc_api_logging" {
  name = "telemetry_poc_api_logging"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "Service": "apigateway.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF

}

resource "aws_iam_role_policy_attachment" "telemetry_poc_api_logging" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
  role       = aws_iam_role.telemetry_poc_api_logging.name
}

resource "aws_lambda_permission" "telemetry_poc_api_lambda_permission" {
  statement_id  = "telemetry_poc_api_lambda_permission"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry_poc.function_name
  principal     = "apigateway.amazonaws.com"

  # The /*/*/* part allows invocation from any stage, method and resource path
  # within API Gateway REST API.
  source_arn = "${aws_api_gateway_rest_api.telemetry_poc.execution_arn}/*/*/*"
}
