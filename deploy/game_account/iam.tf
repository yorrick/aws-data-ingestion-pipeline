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

resource "aws_iam_policy" "github_actions_s3" {
  name = "github_actions_s3"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:PutObject",
                "s3:GetObject",
                "s3:ListBucket"
            ],
            # FIXME use for_each once TF allows it (https://github.com/hashicorp/terraform/issues/24476)
            "Resource": [
              "${module.ca-central-1_telemetry_artifacts.bucket_arn}",
              "${module.ca-central-1_telemetry_artifacts.bucket_arn}/artifacts/*",
              "${module.us-east-1_telemetry_artifacts.bucket_arn}",
              "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*"
            ]
        }
    ]
})
}

resource "aws_iam_policy" "github_actions_lambda" {
  for_each = var.supported_environment_regions

  name = "github_actions_lambda-${each.value}"

  policy = jsonencode(
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "lambda:UpdateFunctionCode",
                "lambda:UpdateFunctionConfiguration",
                "lambda:GetFunctionConfiguration",
                "lambda:GetFunction",
                "lambda:PublishVersion",
                "lambda:UpdateAlias"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:function:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:PublishLayerVersion",
                "lambda:ListLayerVersions"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:layer:*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "lambda:GetLayerVersion"
            ],
            "Resource": [
                "arn:aws:lambda:${each.value}:${data.aws_caller_identity.current.account_id}:layer:*:*"
            ]
        }
    ]
})
}

resource "aws_iam_user_policy_attachment" "github_actions_s3" {
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions_s3.arn
}

resource "aws_iam_user_policy_attachment" "github_actions_lambda" {
  for_each = var.supported_environment_regions
  user = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions_lambda[each.value].arn
}
