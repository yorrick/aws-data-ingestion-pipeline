locals {
  canary_name = "api-uptime-check"
}

# s3 bucket to store canary script, fails, successes.
resource "aws_s3_bucket" "canary_bucket" {
  count = var.create_canaries ? 1 : 0
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-synthetic-canary-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    tf_workspace = terraform.workspace
  }
}

# iam role for our canary
resource "aws_iam_role" "canary_perms" {
  count = var.create_canaries ? 1 : 0
  name               = "${terraform.workspace}-canary-iam"

  # todo: get the correct perms here:
  assume_role_policy = jsonencode(
    {
        "Version": "2012-10-17",
        "Statement": [
            {
                "Sid": "VisualEditor1",
                "Effect": "Allow",
                "Action": "s3:*",
                "Resource": "arn:aws:s3:::test-bucket-policy-phxlabs"
            },
            {
                "Sid": "VisualEditor2",
                "Effect": "Allow",
                "Action": "kms:*",
                "Resource": [
                "kms:Decrypt",
                "kms:DescribeKey",
                "kms:GenerateDataKey*",
                "kms:Encrypt"
              ]
            },
            {
                "Sid": "VisualEditor12",
                "Effect": "Allow",
                "Action": "s3:*",
                "Resource": "arn:aws:s3:::test-bucket-policy-phxlabs/*"
            }
        ]
    }
  )

  tags = {
    tf_workspace = terraform.workspace
  }
}

# the actual source of our canary
data "archive_file" "canary_zip_inline" {
  type        = "zip"
  output_path = "/tmp/canary_zip_inline.zip"

  source {
    content  = templatefile("${path.module}/templates/canary.tmpl", {
      endpoint = var.endpoint
      api-key = var.apikey
    })
    filename = "apiCanaryBlueprint.py"
  }
}


resource "aws_synthetics_canary" "api_uptime_check" {
  count = var.create_canaries ? 1 : 0

  name                 = local.canary_name
  artifact_s3_location = "s3://${aws_s3_bucket.canary_bucket[count.index].bucket}/canary/${local.canary_name}"
  execution_role_arn   = aws_iam_role.canary_perms[count.index].arn
  handler              = "apiCanaryBlueprint.handler"
  start_canary         = true
  zip_file             = "/tmp/canary_zip_inline.zip"
  runtime_version      = "syn-python-selenium-1.3"

  # VPC Config
  # vpc_config {
  #   subnet_ids         =
  #   security_group_ids =
  # }

    run_config {
    active_tracing = true
    timeout_in_seconds = 60
  }

  schedule {
    # todo: different schedules based on prod vs dev?
    expression = "rate(5 minutes)"
  }

}




