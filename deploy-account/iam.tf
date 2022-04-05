resource "aws_iam_role" "aws_api_gateway_account" {
  name = "aws_api_gateway_account"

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

resource "aws_iam_role_policy_attachment" "aws_api_gateway_account" {
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
  role       = aws_iam_role.aws_api_gateway_account.name
}

resource "aws_iam_user" "github_actions" {
  name = "github_actions"
}

# TODO create a bucket to store artifacts, and allow Put|Get Object only on this bucket
resource "aws_iam_policy" "github_actions" {
  policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:GetObject"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry_artifacts.arn}/artifacts/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:UpdateFunctionCode",
                "lambda:UpdateFunctionConfiguration",
                "lambda:GetFunctionConfiguration"
            ],
            "Resource": [
                "arn:aws:lambda:ca-central-1:112254386722:function:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:PublishLayerVersion"
            ],
            "Resource": [
                "arn:aws:lambda:ca-central-1:112254386722:layer:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:GetLayerVersion"
            ],
            "Resource": [
                "arn:aws:lambda:ca-central-1:112254386722:layer:*:*"
            ]
        }
    ]
}
EOF
}

resource "aws_iam_user_policy_attachment" "github_actions" {
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions.arn
}
