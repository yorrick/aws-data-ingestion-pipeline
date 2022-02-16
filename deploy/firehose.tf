resource "aws_iam_role" "telemetry_poc_firehose_role" {
  name = "telemetry_poc_firehose_role"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": "sts:AssumeRole",
      "Principal": {
        "Service": "firehose.amazonaws.com"
      },
      "Effect": "Allow",
      "Sid": ""
    }
  ]
}
EOF
}


resource "aws_iam_role_policy" "telemetry_poc_firehose_role" {
  name = "telemetry_poc_firehose_role"
  role = aws_iam_role.telemetry_poc_firehose_role.id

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
        "${aws_s3_bucket.telemetry_poc_yorrick_jansen.arn}",
        "${aws_s3_bucket.telemetry_poc_yorrick_jansen.arn}/*"
      ]
    },
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "glue:GetTable",
        "glue:GetTableVersion",
        "glue:GetTableVersions"
      ],
      "Resource": [
        "*"
      ]
    },
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "logs:PutLogEvents"
      ],
      "Resource": [
        "*"
      ]
    }
  ]
}
EOF

}


resource "aws_kinesis_firehose_delivery_stream" "telemetry_poc" {
  name        = "telemetry_poc"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.telemetry_poc_firehose_role.arn
    bucket_arn = aws_s3_bucket.telemetry_poc_yorrick_jansen.arn
    prefix = "events/"

    buffer_size = 64
    buffer_interval = 60

    compression_format = "UNCOMPRESSED"

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = "/aws/kinesisfirehose/telemetry_poc"
      log_stream_name = "DestinationDelivery"
    }
  }
}