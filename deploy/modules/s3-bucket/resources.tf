
resource "aws_s3_bucket" "bucket" {
  bucket = var.bucket_name
}

resource "aws_s3_bucket_policy" "bucket" {
  count  = var.bucket_policy != "" ? 1 : 0
  bucket = aws_s3_bucket.bucket.bucket
  policy = var.bucket_policy
}

resource "aws_s3_bucket_ownership_controls" "bucket" {
  bucket = aws_s3_bucket.bucket.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_metric" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  name   = "EntireBucket"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "bucket" {
  bucket = aws_s3_bucket.bucket.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "bucket" {
  bucket = aws_s3_bucket.bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "bucket" {
  bucket = aws_s3_bucket.bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}




resource "aws_s3_bucket" "backup_bucket" {
  count               = var.backups_enabled ? 1 : 0
  provider            = aws.backup
  bucket              = var.backup_bucket_name

  tags = {
    environment = terraform.workspace
  }
}

resource "aws_s3_bucket_ownership_controls" "backup_bucket" {
  count = var.backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.backup_bucket[0].id
  provider = aws.backup

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_metric" "backup_bucket" {
  count = var.backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.backup_bucket[0].id
  name   = "EntireBucket"
  provider            = aws.backup
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backup_bucket" {
  count = var.backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.backup_bucket[0].bucket
  provider            = aws.backup

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "backup_bucket" {
  count = var.backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.backup_bucket[0].id
  provider            = aws.backup
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "backup_bucket" {
  count = var.backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.backup_bucket[0].id
  provider            = aws.backup

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_iam_role" "bucket_replication" {
  count    = var.backups_enabled ? 1 : 0
  name = "${aws_s3_bucket.bucket.bucket}-replication"

  assume_role_policy = jsonencode(
    {
      "Version": "2012-10-17",
      "Statement": [
        {
          "Action": "sts:AssumeRole",
          "Principal": {
            "Service": "s3.amazonaws.com"
          },
          "Condition": {
            "ArnLike": {
              "aws:SourceArn": aws_s3_bucket.bucket.arn
            }
          },
          "Effect": "Allow",
          "Sid": ""
        }
      ]
    }
)
}

resource "aws_iam_policy" "bucket_replication" {
  count    = var.backups_enabled ? 1 : 0
  name = "${aws_s3_bucket.bucket.bucket}-replication"

  policy = jsonencode(
    {
    "Version": "2012-10-17",
    "Statement": [
        {
            "Action": [
                "s3:ListBucket",
                "s3:GetReplicationConfiguration",
                "s3:GetObjectVersionForReplication",
                "s3:GetObjectVersionAcl",
                "s3:GetObjectVersionTagging",
                "s3:GetObjectRetention",
                "s3:GetObjectLegalHold"
            ],
            "Effect": "Allow",
            "Resource": [
                aws_s3_bucket.bucket.arn,
                "${aws_s3_bucket.bucket.arn}/*"
            ]
        },
        {
            "Action": [
                "s3:ReplicateObject",
                "s3:ReplicateDelete",
                "s3:ReplicateTags",
                "s3:GetObjectVersionTagging",
                "s3:ObjectOwnerOverrideToBucketOwner"
            ],
            "Effect": "Allow",
            "Condition": {
                "StringLikeIfExists": {
                    "s3:x-amz-server-side-encryption": [
                        "aws:kms",
                        "AES256"
                    ]
                }
            },
            "Resource": [
                "${aws_s3_bucket.backup_bucket[0].arn}/*"
            ]
        },
        {
            "Action": [
                "kms:Decrypt"
            ],
            "Effect": "Allow",
            "Condition": {
                "StringLike": {
                    "kms:ViaService": "s3.${data.aws_region.main_region.name}.amazonaws.com",
                    "kms:EncryptionContext:aws:s3:arn": [
                        aws_s3_bucket.bucket.arn
                    ]
                }
            },
            "Resource": [
                "arn:aws:kms:${data.aws_region.main_region.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
            ]
        },
        {
            "Action": [
                "kms:Encrypt"
            ],
            "Effect": "Allow",
            "Condition": {
                "StringLike": {
                    "kms:ViaService": [
                        "s3.${data.aws_region.backup_region.name}.amazonaws.com"
                    ],
                    "kms:EncryptionContext:aws:s3:arn": [
                        aws_s3_bucket.backup_bucket[0].arn
                    ]
                }
            },
            "Resource": [
                "arn:aws:kms:${data.aws_region.backup_region.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
            ]
        }
    ]
}
  )
}

resource "aws_iam_role_policy_attachment" "bucket_replication" {
  count    = var.backups_enabled ? 1 : 0
  role       = aws_iam_role.bucket_replication[0].name
  policy_arn = aws_iam_policy.bucket_replication[0].arn
}

resource "aws_s3_bucket_replication_configuration" "bucket_replication" {
  count    = var.backups_enabled ? 1 : 0
  # Must have bucket versioning enabled first
  depends_on = [aws_s3_bucket_versioning.backup_bucket]

  role   = aws_iam_role.bucket_replication[0].arn
  bucket = aws_s3_bucket.bucket.id

  rule {
    status = "Enabled"

    id = "replicate-all-objects"

    # this is not updated when prefix changes, maybe this is a TF bug?
    filter {
      prefix = "events-partitioned"
    }

    delete_marker_replication {
      status = "Enabled"
    }

#    existing_object_replication {
#      status = "Enabled"
#    }

    source_selection_criteria {
      replica_modifications {
        status = "Disabled"
      }
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }

    destination {
      bucket = aws_s3_bucket.backup_bucket[0].arn
      encryption_configuration {
        replica_kms_key_id = "arn:aws:kms:${data.aws_region.backup_region.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
      }
      # By default, Amazon S3 uses the storage class of the source object to create the object replica
      storage_class = "DEEP_ARCHIVE"

      #      replication_time {
      #        status = "Disabled"
      #      }

      #      metrics {
      #        event_threshold {
      #          minutes = 15
      #        }
      #        status = "Enabled"
      #      }
    }
  }
}

resource "aws_s3_bucket_policy" "telemetry_backup" {
  count    = var.backups_enabled ? 1 : 0
  provider = aws.backup
  bucket = aws_s3_bucket.backup_bucket[0].id

  policy = jsonencode(
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Deny",
      "Principal": "*",
      "Action": [
        "s3:DeleteBucket",
        "s3:DeleteBucketPolicy",
        "s3:DeleteBucketWebsite",
        "s3:DeleteObject",
        "s3:DeleteObjectVersion"
      ],
      "Resource": [
        aws_s3_bucket.backup_bucket[0].arn,
        "${aws_s3_bucket.backup_bucket[0].arn}/*"
      ],
      "Condition": {
        "ArnNotLike": {
          "aws:PrincipalArn" : [for arn in data.aws_iam_roles.sso_admin.arns: arn]
        }
      }
    }
  ]
}
)
}
