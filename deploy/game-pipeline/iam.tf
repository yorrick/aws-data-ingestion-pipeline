resource "aws_iam_role" "telemetry_poc_lambda" {
  name               = "${terraform.workspace}-telemetry_poc_lambda"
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

  tags = {
    tf_workspace = terraform.workspace
  }
}

# TODO restrict those permissions
resource "aws_iam_role_policy_attachment" "kinesis_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonKinesisFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role_policy_attachment" "xray_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role_policy_attachment" "cloudwatch_telemetry_poc_lambda" {
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
  role       = aws_iam_role.telemetry_poc_lambda.name
}

resource "aws_iam_role_policy" "glue_telemetry_poc_lambda" {
  name = "${terraform.workspace}-glue_telemetry_poc_lambda"
  role = aws_iam_role.telemetry_poc_lambda.id

  policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "glue:CreateTable",
        "glue:GetTable",
        "glue:UpdateTable"
      ],
      "Resource": [
        "arn:aws:glue:${var.region}:${data.aws_caller_identity.current.account_id}:database/${aws_athena_database.telemetry_poc.name}",
        "arn:aws:glue:${var.region}:${data.aws_caller_identity.current.account_id}:table/${aws_athena_database.telemetry_poc.name}/*",
        "arn:aws:glue:${var.region}:${data.aws_caller_identity.current.account_id}:catalog"
      ]
    }
  ]
}
EOF
}

# Lambda functions that run in your VPC require ec2:DescribeNetworkInterfaces, ec2:CreateNetworkInterface, and ec2:DeleteNetworkInterface, so that it can provision and delete ENIs
resource "aws_iam_role_policy" "network_telemetry_poc_lambda" {
  name = "${terraform.workspace}-network_telemetry_poc_lambda"
  role = aws_iam_role.telemetry_poc_lambda.id

  policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "ec2:DescribeNetworkInterfaces",
                "ec2:CreateNetworkInterface",
                "ec2:DeleteNetworkInterface"
            ],
            "Resource": "*"
        }
    ]
}
EOF

}

resource "aws_iam_role_policy" "s3_telemetry_poc_lambda" {
  name = "${terraform.workspace}-s3_telemetry_poc_lambda"
  role = aws_iam_role.telemetry_poc_lambda.id

  policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "s3:*"
      ],
      "Resource": [
        "${aws_s3_bucket.telemetry_poc.arn}",
        "${aws_s3_bucket.telemetry_poc.arn}/*"
      ]
    }
  ]
}
EOF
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

resource "aws_lambda_permission" "telemetry_poc_api_lambda_alias_permission" {
  statement_id  = "telemetry_poc_api_lambda_alias_permission"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry_poc.function_name
  principal     = "apigateway.amazonaws.com"
  qualifier     = aws_lambda_alias.telemetry_poc.name

  # The /*/*/* part allows invocation from any stage, method and resource path
  # within API Gateway REST API.
  source_arn = "${aws_api_gateway_rest_api.telemetry_poc.execution_arn}/*/*/*"
}

resource "aws_lambda_permission" "telemetry_poc_api_lambda_version_permission" {
  statement_id  = "telemetry_poc_api_lambda_version_permission"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.telemetry_poc.function_name
  principal     = "apigateway.amazonaws.com"
  qualifier     = aws_lambda_function.telemetry_poc.version

  # The /*/*/* part allows invocation from any stage, method and resource path
  # within API Gateway REST API.
  source_arn = "${aws_api_gateway_rest_api.telemetry_poc.execution_arn}/*/*/*"
}



# this is the easiest way of giving access to Athena for datagrip
resource "aws_iam_user" "datagrip_for_athena" {
  name = "${terraform.workspace}-datagrip_for_athena"

  tags = {
    tf_workspace = terraform.workspace
  }
}

# TODO clean up this policy
resource "aws_iam_policy" "datagrip_for_athena" {
  policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "athena:*"
            ],
            "Resource": [
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "glue:CreateDatabase",
                "glue:DeleteDatabase",
                "glue:GetDatabase",
                "glue:GetDatabases",
                "glue:UpdateDatabase",
                "glue:CreateTable",
                "glue:DeleteTable",
                "glue:BatchDeleteTable",
                "glue:UpdateTable",
                "glue:GetTable",
                "glue:GetTables",
                "glue:BatchCreatePartition",
                "glue:CreatePartition",
                "glue:DeletePartition",
                "glue:BatchDeletePartition",
                "glue:UpdatePartition",
                "glue:GetPartition",
                "glue:GetPartitions",
                "glue:BatchGetPartition"
            ],
            "Resource": [
                "*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetBucketLocation",
                "s3:GetObject",
                "s3:ListBucket",
                "s3:ListBucketMultipartUploads",
                "s3:ListMultipartUploadParts",
                "s3:AbortMultipartUpload",
                "s3:CreateBucket",
                "s3:PutObject"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry_poc.arn}",
                "${aws_s3_bucket.telemetry_poc.arn}/*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetBucketLocation",
                "s3:GetObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "${aws_s3_bucket.telemetry_poc.arn}",
                "${aws_s3_bucket.telemetry_poc.arn}/*"
            ]
        }
    ]
}
EOF

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_iam_user_policy_attachment" "datagrip_for_athena" {
  user = aws_iam_user.datagrip_for_athena.name
  policy_arn = aws_iam_policy.datagrip_for_athena.arn

# Create this by hand in web console so at least credentials are not stored in TF state file
#resource "aws_iam_access_key" "datagrip_for_athena" {
#  user = aws_iam_user.datagrip_for_athena.id
}
