locals {
  artifacts_bucket_prefix = "phxlabs-${var.account_name}-telemetry-artifacts"
}

resource "aws_kms_alias" "s3_artifacts" {
  target_key_id = aws_kms_key.s3_artifacts.id
  name = "alias/s3-artifacts"
}

resource "aws_kms_key" "s3_artifacts" {
  description             = "Key for S3 artifacts, to be able to encrypt data while allowing cross account access"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Allow",
          "Principal" : {
            "AWS" : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          },
          "Action" : "kms:*",
          "Resource" : "*"
        },
        {
          "Effect": "Allow",
          "Principal": "*",
          "Action": [
            "kms:Encrypt*",
            "kms:Decrypt*",
            "kms:ReEncrypt*",
            "kms:GenerateDataKey*",
            "kms:Describe*"
          ],
          "Resource": "*"
          "Condition": {
            "StringEquals": {
              "aws:PrincipalOrgID": data.aws_organizations_organization.organization.id
            }
          }
        }
      ]
    }
)
}

module "us-east-1_telemetry_artifacts" {
  source                 = "../modules/artifacts-s3-bucket"
  bucket_prefix          = local.artifacts_bucket_prefix
  kms_key_arn             = aws_kms_key.s3_artifacts.arn
}

resource "aws_s3_account_public_access_block" "default" {
  block_public_acls   = true
  block_public_policy = true
  ignore_public_acls  = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "us-east-1_telemetry_artifacts" {
  bucket = module.us-east-1_telemetry_artifacts.bucket_name
  policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Principal": "*",
              "Action": [
                  "s3:GetObject",
                  "s3:PutObject",
                  "s3:ListBucket",
              ],
              "Resource": [
                  module.us-east-1_telemetry_artifacts.bucket_arn,
                  "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*",
              ],
              "Effect": "Allow",
              "Condition": {
                  "StringEquals": {
                      "aws:PrincipalOrgID": data.aws_organizations_organization.organization.id
                  }
              }
          },
          {
              "Sid": "AllowSSLRequestsOnly",
              "Action": "s3:*",
              "Effect": "Deny",
              "Resource": [
                  module.us-east-1_telemetry_artifacts.bucket_arn,
                  "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*",
              ],
              "Condition": {
                  "Bool": {
                       "aws:SecureTransport": "false"
                  }
              },
             "Principal": "*"
          }
      ]
    }
  )
}

#https://aws.amazon.com/premiumsupport/knowledge-center/cross-account-access-s3/

resource "aws_ssm_parameter" "account_name" {
  name  = "/account/outputs/ACCOUNT_NAME"
  type  = "String"
  value = var.account_name
}

module "legacy_data" {
  source                 = "../modules/s3-bucket"
  bucket_name          = "phxlabs-legacy-data-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
  backups_enabled = true
  backup_bucket_name = "phxlabs-legacy-data-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}.backup-${data.aws_region.backup.name}"

  providers = {
    aws.backup = aws.backup
  }
}

resource "aws_s3_bucket_intelligent_tiering_configuration" "legacy_data" {
  bucket = module.legacy_data.bucket_name
  name   = "event-transition-to-intelligent-tiering"

  tiering {
    access_tier = "ARCHIVE_ACCESS"
    days        = 180
  }

  tiering {
    access_tier = "DEEP_ARCHIVE_ACCESS"
    days        = 360
  }
}


locals {
  main_region_logging_bucket_name = "phxlabs-logging-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
  backup_region_logging_bucket_name = "phxlabs-logging-${data.aws_caller_identity.current.account_id}-${data.aws_region.backup.name}"
}

module "main_region_logging_bucket" {
  source = "../modules/logging-bucket"

  logging_bucket_name = local.main_region_logging_bucket_name

  providers = {
    aws = aws.main
  }
}

module "backup_region_logging_bucket" {
  source = "../modules/logging-bucket"

  logging_bucket_name = local.backup_region_logging_bucket_name

  providers = {
    aws = aws.backup
  }
}

resource "aws_s3_bucket_logging" "bucket_logging" {
  for_each = toset([
    module.legacy_data.bucket_name,
    "phxlabs-ops-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}",
    module.us-east-1_telemetry_artifacts.bucket_name,
    aws_s3_bucket.wafrulesdb.bucket,
  ])

  bucket = each.value
  target_bucket = local.main_region_logging_bucket_name
  target_prefix = "logs/${each.value}/"

  provider = aws.main

  depends_on = [
    module.main_region_logging_bucket
  ]
}