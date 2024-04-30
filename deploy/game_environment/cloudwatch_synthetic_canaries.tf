locals {
  canary_name = "${terraform.workspace}_api-uptime-check"
}

# s3 bucket to store canary script, fails, successes.
resource "aws_s3_bucket" "canary_bucket" {
  count = var.create_canaries ? 1 : 0
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-synthetic-canary-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

resource "aws_s3_bucket_versioning" "canary_bucket" {
  count = var.create_canaries ? 1 : 0
  bucket = aws_s3_bucket.canary_bucket[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "canary_bucket" {
  count = var.create_canaries ? 1 : 0
  bucket = aws_s3_bucket.canary_bucket[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}


resource "aws_s3_bucket_ownership_controls" "canary_bucket" {
  count = var.create_canaries ? 1 : 0
  bucket = aws_s3_bucket.canary_bucket[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# iam policy for our canary
resource "aws_iam_policy" "canary_perms" {
  count = var.create_canaries ? 1 : 0
  name  = "${terraform.workspace}-canary-iam-policy"

  policy  = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Action" : "s3:*",
          "Resource" : [
            aws_s3_bucket.canary_bucket[count.index].arn,
            "${aws_s3_bucket.canary_bucket[count.index].arn}/*"
          ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:ListAllMyBuckets",
                "xray:PutTraceSegments"
            ],
            "Resource": [
                "*"
            ]
        },

        {
          "Effect" : "Allow",
          "Action" : [
            "kms:*"
          ],
          "Resource" : "*"
        },

        {
            "Effect": "Allow",
            "Resource": "*",
            "Action": "cloudwatch:PutMetricData",
            "Condition": {
                "StringEquals": {
                    "cloudwatch:namespace": "CloudWatchSynthetics"
                }
            }
        },

        {
            "Effect": "Allow",
            "Resource": "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${aws_synthetics_canary.api_uptime_check[count.index].name}:*",
            "Action": [
              "logs:CreateLogStream",
              "logs:CreateLogGroup",
              "logs:PutLogEvents",
            ]
        },

        {
            "Effect": "Allow",
            "Action": [
              "ssm:DescribeParameters",
              "ssm:GetParameter",
              "ssm:GetParameters",
              "ssm:GetParametersByPath"
            ],

            "Resource": ["*"]
        }

      ]
    }
  )

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

# iam role for our canary
resource "aws_iam_role" "canary_iam" {
  count = var.create_canaries ? 1 : 0
  name        = "${terraform.workspace}-canary-iam-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
        {
          Action    = "sts:AssumeRole"
          Effect    = "Allow"
          Principal = {
            Service = "events.amazonaws.com"
          }
        },

        {
          Action = "sts:AssumeRole"
          Effect = "Allow"
          Principal = {
            Service = "lambda.amazonaws.com"
          }
        }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "canary_role_policy" {
  count      = var.create_canaries ? 1 : 0
  role       = aws_iam_role.canary_iam[count.index].id
  policy_arn = aws_iam_policy.canary_perms[count.index].arn
}

# the actual source of our canary
data "archive_file" "canary_zip_inline" {
  count = var.create_canaries ? 1 : 0

  type        = "zip"
  output_path = "/tmp/canary_zip_inline.zip"

  source {
    content  = templatefile("${path.module}/templates/canary.tmpl", {
      endpoint = aws_ssm_parameter.raw_api_endpoint.name
      api-key = aws_ssm_parameter.api_key.name
    })
    filename = "python/apiCanaryBlueprint.py"  # needs to be in "python" for canaries to find it.
  }
}


resource "aws_synthetics_canary" "api_uptime_check" {
  count = var.create_canaries ? 1 : 0

  name                 = local.canary_name

  artifact_s3_location = "s3://${aws_s3_bucket.canary_bucket[count.index].bucket}/canary/${local.canary_name}"
  execution_role_arn   = aws_iam_role.canary_iam[count.index].arn
  handler              = "apiCanaryBlueprint.handler"
  start_canary         = true
  zip_file             = "/tmp/canary_zip_inline.zip"
  runtime_version      = "syn-python-selenium-3.0"

  # VPC Config
  # vpc_config {
  #   subnet_ids         =
  #   security_group_ids =
  # }

    run_config {
      timeout_in_seconds = 60
  }

  schedule {
    # todo: different schedules based on prod vs dev?
    expression = "rate(30 minutes)"
  }

}




