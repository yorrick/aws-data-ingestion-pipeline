# Provides a way to specify settings for the API Gateway service per AWS account.
# Currently, it only supports one argument: cloudwatch_role_arn,
# which specifies the IAM role that API Gateway will assume to talk to other AWS services
resource "aws_api_gateway_account" "account" {
  cloudwatch_role_arn = aws_iam_role.aws_api_gateway_account.arn
}
