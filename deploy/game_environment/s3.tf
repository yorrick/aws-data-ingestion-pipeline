resource "aws_s3_bucket" "telemetry" {
  bucket = "${replace(data.terraform_remote_state.game_account.outputs.account_name, "_", "-")}-${replace(terraform.workspace, "_", "-")}-phxlabs-telemetry"

  tags = {
    application = "hydra-telemetry-aws-global"
    # do not update this without updating event bridge rule in ops account for Macie
    type = "raw-data"
  }
}

resource "aws_s3_bucket_ownership_controls" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_metric" "entire_telemetry_bucket" {
  bucket = aws_s3_bucket.telemetry.id
  name   = "EntireBucket"
}

resource "aws_s3_bucket_metric" "events_partitioned" {
  bucket = aws_s3_bucket.telemetry.id
  name   = "${terraform.workspace}-events_partitioned"

  filter {
    prefix = var.output_prefix
  }
}

resource "aws_s3_bucket_metric" "firehose_errors" {
  bucket = aws_s3_bucket.telemetry.id
  name   = "${terraform.workspace}-firehose_errors"

  filter {
    prefix = "${var.error_output_prefix}/"
  }
}

data "aws_iam_policy_document" "allow_ssl_requests_only" {
  statement {
    sid    = "AllowSSLRequestsOnly"
    effect = "Deny"
    principals {
      identifiers = ["*"]
      type        = "*"
    }
    actions = [
      "s3:*",
    ]
    resources = [
      aws_s3_bucket.telemetry.arn,
      "${aws_s3_bucket.telemetry.arn}/*"
    ]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

data "aws_iam_policy_document" "prevent_deletes_in_events_partitioned" {
  statement {
    sid    = "prevent_deletes_in_events_partitioned"
    effect = "Deny"
    principals {
      identifiers = ["*"]
      type        = "*"
    }
    actions = [
      "s3:DeleteBucket",
      "s3:DeleteBucketPolicy",
      "s3:DeleteBucketWebsite",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion"
    ]
    resources = [
      aws_s3_bucket.telemetry.arn,
      "${aws_s3_bucket.telemetry.arn}/${var.output_prefix}/*"
    ]
    condition {
      test     = "ArnNotLike"
      values   = [for arn in data.aws_iam_roles.sso_admin.arns : arn]
      variable = "aws:PrincipalArn"
    }
  }
}

data "aws_iam_policy_document" "prevent_deletes_in_athena_results" {
  statement {
    sid    = "prevent_deletes_in_athena_results"
    effect = "Deny"
    principals {
      identifiers = ["*"]
      type        = "*"
    }
    actions = [
      "s3:DeleteObject",
      "s3:DeleteObjectVersion"
    ]
    resources = [
      aws_s3_bucket.telemetry.arn,
      "${aws_s3_bucket.telemetry.arn}/${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/*"
    ]
    condition {
      test   = "ArnNotLike"
      values = concat(
        [data.terraform_remote_state.game_account.outputs.github_actions_role_arn],
        var.create_ecs_resources ? [module.dbt_processing[0].dbt_task_role_arn] : [],
        [for arn in data.aws_iam_roles.sso_admin.arns : arn],
        [for arn in data.aws_iam_roles.sso_poweruser.arns : arn],
      )
      variable = "aws:PrincipalArn"
    }
  }
}

data "aws_iam_policy_document" "analytics_account_bucket_access" {
  statement {
    sid    = "AnalyticsAccountBucketAccess"
    effect = "Allow"
    principals {
      identifiers = [
        local.analytics_qs_role_arn,
        local.analytics_power_user_role_arn,
        local.analytics_sso_admin_role_arn,
        local.hex_user_arn
      ]
      type        = "AWS"
    }
    actions = [
      "s3:ListBucket",
      "s3:GetObject",
      "s3:GetObjectVersion"
    ]
    resources = [
      aws_s3_bucket.telemetry.arn,
      "${aws_s3_bucket.telemetry.arn}/*"
    ]
  }
}

data "aws_iam_policy_document" "telemetry_combined" {
  source_policy_documents = concat(
    [
      data.aws_iam_policy_document.prevent_deletes_in_events_partitioned.json,
      data.aws_iam_policy_document.prevent_deletes_in_athena_results.json,
      data.aws_iam_policy_document.allow_ssl_requests_only.json,
    ],
    var.allow_analytics_qs_access ? [data.aws_iam_policy_document.analytics_account_bucket_access.json] : [],
  )
}

resource "aws_s3_bucket_policy" "telemetry" {
#  count  = var.allow_analytics_qs_access || var.s3_backups_enabled ? 1 : 0
  bucket = aws_s3_bucket.telemetry.id
  policy = data.aws_iam_policy_document.telemetry_combined.json
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry" {
  bucket = aws_s3_bucket.telemetry.bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry" {
  bucket = aws_s3_bucket.telemetry.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "intelligent_tiering" {
  bucket = aws_s3_bucket.telemetry.bucket

  dynamic "rule" {
    for_each = toset([
      "${var.output_prefix}/",
      "${data.terraform_remote_state.game_account.outputs.athena_result_prefix}/",
    ])
    content {
      id = "${var.output_prefix}-${rule.value}"

      filter {
        prefix = rule.value
      }

      transition {
        days          = 1
        storage_class = "INTELLIGENT_TIERING"
      }

      noncurrent_version_transition {
        noncurrent_days = 1
        storage_class   = "INTELLIGENT_TIERING"
      }

      abort_incomplete_multipart_upload {
        days_after_initiation = 7
      }

      status = "Enabled"
    }
  }

  provider = aws
}

resource "aws_s3_bucket_intelligent_tiering_configuration" "telemetry" {
  bucket = aws_s3_bucket.telemetry.bucket
  name   = "intelligent-tiering-configuration"

  filter {
    prefix = "${var.output_prefix}/"
  }

  tiering {
    access_tier = "ARCHIVE_ACCESS"
    days        = 365
  }

#  tiering {
#    access_tier = "DEEP_ARCHIVE_ACCESS"
#    days        = 730
#  }
}


resource "aws_s3_bucket" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  provider = aws.backup
  bucket   = "${replace(terraform.workspace, "_", "-")}-telemetry-backup-${data.aws_caller_identity.current.account_id}-${data.aws_region.backup.name}"
  #  object_lock_enabled = true

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_s3_bucket_ownership_controls" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  bucket   = aws_s3_bucket.telemetry_backup[0].id
  provider = aws.backup

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

#resource "aws_s3_bucket_object_lock_configuration" "telemetry_backup" {
#  count    = var.s3_backups_enabled ? 1 : 0
#  provider = aws.backup
#  bucket   = aws_s3_bucket.telemetry_backup[0].bucket
#  object_lock_enabled = "Enabled"
#
#  rule {
#    default_retention {
#      # In governance mode, users can't overwrite or delete an object version or alter its lock settings unless they have special permissions
#      # https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock-overview.html#object-lock-retention-modes
#      mode = "COMPLIANCE"
#      days = var.s3_backups_object_lock_in_days
#    }
#  }
#}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  provider = aws.backup
  bucket   = aws_s3_bucket.telemetry_backup[0].bucket

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  provider = aws.backup
  bucket   = aws_s3_bucket.telemetry_backup[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  provider = aws.backup
  bucket   = aws_s3_bucket.telemetry_backup[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_iam_role" "telemetry_replication" {
  count = var.s3_backups_enabled ? 1 : 0
  name  = "${terraform.workspace}-s3-telemetry-replication"

  assume_role_policy = <<POLICY
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": "sts:AssumeRole",
      "Principal": {
        "Service": "s3.amazonaws.com"
      },
      "Effect": "Allow",
      "Sid": ""
    }
  ]
}
POLICY
}

resource "aws_iam_policy" "telemetry_replication" {
  count = var.s3_backups_enabled ? 1 : 0
  name  = "${terraform.workspace}-s3-telemetry-replication"

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Action" : [
            "s3:ListBucket",
            "s3:GetReplicationConfiguration",
            "s3:GetObjectVersionForReplication",
            "s3:GetObjectVersionAcl",
            "s3:GetObjectVersionTagging",
            "s3:GetObjectRetention",
            "s3:GetObjectLegalHold"
          ],
          "Effect" : "Allow",
          "Resource" : [
            aws_s3_bucket.telemetry.arn,
            "${aws_s3_bucket.telemetry.arn}/*"
          ]
        },
        {
          "Action" : [
            "s3:ReplicateObject",
            "s3:ReplicateDelete",
            "s3:ReplicateTags",
            "s3:GetObjectVersionTagging",
            "s3:ObjectOwnerOverrideToBucketOwner"
          ],
          "Effect" : "Allow",
          "Condition" : {
            "StringLikeIfExists" : {
              "s3:x-amz-server-side-encryption" : [
                "aws:kms",
                "AES256"
              ]
            }
          },
          "Resource" : [
            "${aws_s3_bucket.telemetry_backup[0].arn}/*"
          ]
        },
        {
          "Action" : [
            "kms:Decrypt"
          ],
          "Effect" : "Allow",
          "Condition" : {
            "StringLike" : {
              "kms:ViaService" : "s3.${var.environment_region}.amazonaws.com",
              "kms:EncryptionContext:aws:s3:arn" : [
                aws_s3_bucket.telemetry.arn
              ]
            }
          },
          "Resource" : [
            "arn:aws:kms:${var.environment_region}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
          ]
        },
        {
          "Action" : [
            "kms:Encrypt"
          ],
          "Effect" : "Allow",
          "Condition" : {
            "StringLike" : {
              "kms:ViaService" : [
                "s3.${data.aws_region.backup.name}.amazonaws.com"
              ],
              "kms:EncryptionContext:aws:s3:arn" : [
                aws_s3_bucket.telemetry_backup[0].arn
              ]
            }
          },
          "Resource" : [
            "arn:aws:kms:${data.aws_region.backup.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
          ]
        }
      ]
    }
  )
}

resource "aws_iam_role_policy_attachment" "telemetry_replication" {
  count      = var.s3_backups_enabled ? 1 : 0
  role       = aws_iam_role.telemetry_replication[0].name
  policy_arn = aws_iam_policy.telemetry_replication[0].arn
}

resource "aws_s3_bucket_replication_configuration" "telemetry_replication" {
  count      = var.s3_backups_enabled ? 1 : 0
  # Must have bucket versioning enabled first
  depends_on = [aws_s3_bucket_versioning.telemetry_backup]

  role   = aws_iam_role.telemetry_replication[0].arn
  bucket = aws_s3_bucket.telemetry.id

  rule {
    status = "Enabled"

    id = "events-partitioned"

    filter {
      prefix = var.output_prefix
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
      bucket = aws_s3_bucket.telemetry_backup[0].arn
      encryption_configuration {
        replica_kms_key_id = "arn:aws:kms:${data.aws_region.backup.name}:${data.aws_caller_identity.current.account_id}:alias/aws/s3"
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

# TODO DENY NON SSL ACCESS TO THE BUCKET
resource "aws_s3_bucket_policy" "telemetry_backup" {
  count    = var.s3_backups_enabled ? 1 : 0
  provider = aws.backup
  bucket   = aws_s3_bucket.telemetry_backup[0].id

  policy = jsonencode(
    {
      "Version" : "2012-10-17",
      "Statement" : [
        {
          "Effect" : "Deny",
          "Principal" : "*",
          "Action" : [
            "s3:DeleteBucket",
            "s3:DeleteBucketPolicy",
            "s3:DeleteBucketWebsite",
            "s3:DeleteObject",
            "s3:DeleteObjectVersion"
          ],
          "Resource" : [
            aws_s3_bucket.telemetry_backup[0].arn,
            "${aws_s3_bucket.telemetry_backup[0].arn}/*"
          ],
          "Condition" : {
            "ArnNotLike" : {
              "aws:PrincipalArn" : [for arn in data.aws_iam_roles.sso_admin.arns : arn]
            }
          }
        },
        {
            "Sid": "AllowSSLRequestsOnly",
            "Action": "s3:*",
            "Effect": "Deny",
            "Resource": [
                aws_s3_bucket.telemetry_backup[0].arn,
            "${aws_s3_bucket.telemetry_backup[0].arn}/*"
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

resource "aws_s3_bucket_logging" "main_region_bucket_logging" {
  for_each = toset(concat(
    [aws_s3_bucket.telemetry.bucket],
    var.create_canaries ? [aws_s3_bucket.canary_bucket[0].bucket] : [],
  ))

  bucket = each.value
  target_bucket = data.terraform_remote_state.game_account.outputs.main_region_logging_bucket_name
  target_prefix = "logs/${each.value}/"
}

resource "aws_s3_bucket_logging" "backup_region_bucket_logging" {
  for_each = toset(var.s3_backups_enabled ? [aws_s3_bucket.telemetry_backup[0].bucket] : [])

  bucket = each.value
  target_bucket = data.terraform_remote_state.game_account.outputs.backup_region_logging_bucket_name
  target_prefix = "logs/${each.value}/"

  provider = aws.backup
}
