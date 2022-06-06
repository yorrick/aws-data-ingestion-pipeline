


resource "aws_iam_role" "telemetry_firehose_role" {
  name = "${terraform.workspace}-telemetry_firehose_role"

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

  tags = {
    tf_workspace = terraform.workspace
  }
}


resource "aws_iam_role_policy" "telemetry_firehose_role" {
  name = "${terraform.workspace}-telemetry_firehose_role"
  role = aws_iam_role.telemetry_firehose_role.id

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
        "${aws_s3_bucket.telemetry.arn}",
        "${aws_s3_bucket.telemetry.arn}/*"
      ]
    },
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "logs:PutLogEvents"
      ],
      "Resource": [
        "${aws_cloudwatch_log_group.telemetry.arn}"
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
    },
    {
      "Sid": "",
      "Effect": "Allow",
      "Action": [
        "kinesis:DescribeStreamSummary",
        "kinesis:DescribeStream",
        "kinesis:GetShardIterator",
        "kinesis:GetRecords"
      ],
      "Resource": [
        "${aws_kinesis_stream.telemetry.arn}"
      ]
    }
  ]
}
EOF
}

resource "aws_cloudwatch_log_group" "telemetry" {
  name              = "/aws/kinesisfirehose/${terraform.workspace}-telemetry"
  retention_in_days = 30
  kms_key_id = aws_kms_key.cloudwatch_log_group.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_cloudwatch_log_stream" "telemetry" {
  name           = "S3Delivery"
  log_group_name = aws_cloudwatch_log_group.telemetry.name
}

resource "aws_kinesis_stream" "telemetry" {
  name             = "${terraform.workspace}-telemetry"
#  shard_count      = 10
  retention_period = 24
  encryption_type  = "KMS"
  kms_key_id       = "alias/aws/kinesis"

  shard_level_metrics = [
    "IncomingBytes",
    "OutgoingBytes",
    "ReadProvisionedThroughputExceeded",
    "WriteProvisionedThroughputExceeded",
  ]

  stream_mode_details {
    stream_mode = "ON_DEMAND"
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_kinesis_firehose_delivery_stream" "telemetry" {
  name        = "${terraform.workspace}-telemetry"
  destination = "extended_s3"

  kinesis_source_configuration {
    kinesis_stream_arn = aws_kinesis_stream.telemetry.arn
    role_arn = aws_iam_role.telemetry_firehose_role.arn
  }

  extended_s3_configuration {
    role_arn   = aws_iam_role.telemetry_firehose_role.arn
    bucket_arn = aws_s3_bucket.telemetry.arn

    buffer_size     = var.firehose_buffer_size_in_mb
    buffer_interval = var.firehose_buffer_size_in_seconds

    compression_format = "UNCOMPRESSED"

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = aws_cloudwatch_log_group.telemetry.name
      log_stream_name = aws_cloudwatch_log_stream.telemetry.name
    }

    # see https://github.com/hashicorp/terraform-provider-aws/issues/22934
    # https://github.com/hashicorp/terraform-provider-aws/pull/20769
    dynamic_partitioning_configuration {
      enabled = true
#      retry_options {
#        duration_in_seconds = 300
#      }
    }

#    prefix  = "${var.output_prefix}/!{partitionKeyFromQuery:event_name}/!{timestamp:yyyy}/!{timestamp:MM}/!{timestamp:dd}/!{timestamp:HH}/"
    prefix  = "events-partitioned/!{partitionKeyFromQuery:event_name}/!{partitionKeyFromQuery:version}/!{partitionKeyFromQuery:timestamp_year}/!{partitionKeyFromQuery:timestamp_month}/!{partitionKeyFromQuery:timestamp_day}/!{partitionKeyFromQuery:timestamp_hour}/"
    error_output_prefix = "events-partitioned-errors/"

    processing_configuration {
      enabled = true

      # TODO test record deaggregation (Open a ticket for support and try to find out whether we could indeed lose messages
      # by using deaggregation)
  #    # Multi record deaggregation = enabled, Multi record deaggregation type = JSON
  #    processors {
  #      type = "RecordDeAggregation"
  #      parameters {
  #        parameter_name  = "SubRecordType"
  #        parameter_value = "JSON"
  #      }
  #    }
  #
  #    # New line delimiter = enabled
  #    processors {
  #      type = "AppendDelimiterToRecord"
  #    }

      # dynamic partitioning keys, Inline parsing for JSON  = enabled
      processors {
        type = "MetadataExtraction"
        parameters {
          parameter_name = "MetadataExtractionQuery"
          # jq does not support milliseconds, so we need to split timestamp first to get rid of milliseconds before parsing the timestamp
          parameter_value = "{event_name:.event_name,version:.version,timestamp_year:.timestamp | split(\".\") | .[0] | strptime(\"%Y-%m-%d %H:%M:%S\") | strftime(\"%Y\"),timestamp_month:.timestamp | split(\".\") | .[0] | strptime(\"%Y-%m-%d %H:%M:%S\") | strftime(\"%m\"),timestamp_day:.timestamp | split(\".\") | .[0] | strptime(\"%Y-%m-%d %H:%M:%S\") | strftime(\"%d\"),timestamp_hour:.timestamp | split(\".\") | .[0] | strptime(\"%Y-%m-%d %H:%M:%S\") | strftime(\"%H\")}"
        }

        parameters {
          parameter_name  = "JsonParsingEngine"
          parameter_value = "JQ-1.6"
        }
      }
    }
  }

  tags = {
    tf_workspace = terraform.workspace
  }
}