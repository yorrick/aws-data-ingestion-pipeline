resource "aws_macie2_classification_export_configuration" "export" {
  s3_destination {
    bucket_name = module.macie_s3_bucket.bucket_name
    key_prefix  = "findings/"
    kms_key_arn = aws_kms_alias.macie.arn
  }
}

locals {
  macie_bucket_name = "macie-${data.aws_caller_identity.current.account_id}-${data.aws_region.main.name}"
}

module "macie_s3_bucket" {
  source = "../modules/s3-bucket"
  bucket_name = local.macie_bucket_name

  bucket_policy = jsonencode(
    {
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "Deny non-HTTPS access",
      "Effect": "Deny",
      "Principal": "*",
      "Action": "s3:*",
      "Resource": "arn:aws:s3:::${local.macie_bucket_name}/*",
      "Condition": {
        "Bool": {
          "aws:SecureTransport": "false"
        }
      }
    },
    {
      "Sid": "Deny incorrect encryption header. This is optional",
      "Effect": "Deny",
      "Principal": {
        "Service": "macie.amazonaws.com"
      },
      "Action": "s3:PutObject",
      "Resource": "arn:aws:s3:::${local.macie_bucket_name}/*",
      "Condition": {
        "StringNotEquals": {
          "s3:x-amz-server-side-encryption-aws-kms-key-id": "arn:aws:kms:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:key/a67d4fad-e81c-4a84-94c0-fc6fa3c96c9d"
        }
      }
    },
    {
      "Sid": "Deny unencrypted object uploads. This is optional",
      "Effect": "Deny",
      "Principal": {
        "Service": "macie.amazonaws.com"
      },
      "Action": "s3:PutObject",
      "Resource": "arn:aws:s3:::${local.macie_bucket_name}/*",
      "Condition": {
        "StringNotEquals": {
          "s3:x-amz-server-side-encryption": "aws:kms"
        }
      }
    },
    {
      "Sid": "Allow Macie to upload objects to the bucket",
      "Effect": "Allow",
      "Principal": {
        "Service": "macie.amazonaws.com"
      },
      "Action": "s3:PutObject",
      "Resource": "arn:aws:s3:::${local.macie_bucket_name}/*",
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": data.aws_caller_identity.current.account_id
        },
        "ArnLike": {
          "aws:SourceArn": [
            "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:export-configuration:*",
            "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:classification-job/*"
          ]
        }
      }
    },
    {
      "Sid": "Allow Macie to use the getBucketLocation operation",
      "Effect": "Allow",
      "Principal": {
        "Service": "macie.amazonaws.com"
      },
      "Action": "s3:GetBucketLocation",
      "Resource": "arn:aws:s3:::${local.macie_bucket_name}",
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": data.aws_caller_identity.current.account_id
        },
        "ArnLike": {
          "aws:SourceArn": [
            "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:export-configuration:*",
            "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:classification-job/*"
          ]
        }
      }
    }
  ]
}
  )

  providers = {
    # give default provider, it is not used since backups are not enabled
    aws.backup = aws
  }
}


resource "aws_kms_alias" "macie" {
  target_key_id = aws_kms_key.macie.id
  name = "alias/macie"
}

resource "aws_kms_key_policy" "macie" {
  key_id = aws_kms_key.macie.id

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
            "Sid": "Allow Admin to use the key",
            "Effect": "Allow",
            "Principal": {
                "AWS": tolist(data.aws_iam_roles.sso_admin.arns)[0]
            },
            "Action": [
                "kms:Encrypt",
                "kms:Decrypt",
                "kms:ReEncrypt*",
                "kms:GenerateDataKey*",
                "kms:DescribeKey"
            ],
            "Resource": aws_kms_key.macie.arn
        },
        {
          "Sid": "Allow Macie to use the key",
          "Effect": "Allow",
          "Principal": {
            "Service": "macie.amazonaws.com"
          },
          "Action": [
            "kms:GenerateDataKey",
            "kms:Encrypt"
          ],
          "Resource": aws_kms_key.macie.arn,
          "Condition": {
            "StringEquals": {
              "aws:SourceAccount": data.aws_caller_identity.current.account_id
            },
            "ArnLike": {
              "aws:SourceArn": [
                "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:export-configuration:*",
                "arn:aws:macie2:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:classification-job/*"
              ]
            }
          }
        },
      ]
    }
  )
}

resource "aws_kms_key" "macie" {
  description             = "Key for Macie"
  deletion_window_in_days = 30
  enable_key_rotation     = true
}
