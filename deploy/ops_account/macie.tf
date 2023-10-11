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

# https://aws.amazon.com/blogs/security/how-to-query-and-visualize-macie-sensitive-data-discovery-results-with-athena-and-quicksight/
resource "aws_athena_database" "macie_results" {
  name   = "macie_results"
  bucket = module.macie_s3_bucket.bucket_name
}

resource "aws_glue_catalog_table" "maciedetail_all_jobs" {
  name          = "maciedetail_all_jobs"
  database_name = aws_athena_database.macie_results.name

  table_type = "EXTERNAL_TABLE"

#  lifecycle {
#    ignore_changes = [
#      # ignore changes to the columns because TF generates changes all the time without any changes
#      storage_descriptor[0].columns,
#    ]
#  }

  #  s3://macie-899095441857-us-east-1/findings/AWSLogs/899095441857/Macie/us-east-1/automated-sensitive-data-discovery/944396068684/
  partition_keys {
    name = "account_id"
    type = "string"
  }


  parameters = {
    "EXTERNAL"           = "TRUE"
    "has_encrypted_data" = false
    "projection.enabled" = true,

    "projection.account_id.type" = "enum"
    "projection.account_id.values" = join(",", concat(
        keys(data.external.liveops_facing_accounts.result),
        keys(data.external.phoenix_facing_accounts.result),
        keys(data.external.client_facing_accounts.result),
        [data.aws_caller_identity.current.account_id],
      )
    )

    "storage.location.template" = "s3://${module.macie_s3_bucket.bucket_name}/findings/AWSLogs/${data.aws_caller_identity.current.account_id}/Macie/${data.aws_region.main.name}/automated-sensitive-data-discovery/$${account_id}/"
  }

  # https://docs.aws.amazon.com/athena/latest/ug/waf-logs.html#create-waf-table-partition-projection
  storage_descriptor {
    location      = "s3://${module.macie_s3_bucket.bucket_name}/findings/AWSLogs/${data.aws_caller_identity.current.account_id}/Macie/${data.aws_region.main.name}/automated-sensitive-data-discovery/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.IgnoreKeyTextOutputFormat"

    ser_de_info {
      name                  = "jsonserde"
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"

      parameters = {
        "serialization.format" = "1"
      }
    }

    columns {
      name = "category"
      type = "string"
    }

    columns {
      name = "classificationdetails"
      type = "struct<jobArn:string,result:struct<status:struct<code:string,reason:string>,sizeClassified:string,mimeType:string,sensitiveData:array<struct<category:string,totalCount:string,detections:array<struct<type:string,count:string,occurrences:struct<lineRanges:array<struct<start:string,end:string,startColumn:string>>,pages:array<struct<pageNumber:string>>,records:array<struct<recordIndex:string,jsonPath:string>>,cells:array<struct<row:string,column:string,columnName:string,cellReference:string>>>>>>>,customDataIdentifiers:struct<totalCount:string,detections:array<struct<arn:string,name:string,count:string,occurrences:struct<lineRanges:array<struct<start:string,end:string,startColumn:string>>,pages:array<string>,records:array<string>,cells:array<string>>>>>>,detailedResultsLocation:string,jobId:string, originType:string>"
    }

    columns {
      name = "createdat"
      type = "string"
    }

    columns {
      name = "description"
      type = "string"
    }

    columns {
      name = "id"
      type = "string"
    }

    columns {
      name = "partition"
      type = "string"
    }

    columns {
      name = "region"
      type = "string"
    }

    columns {
      name = "resourcesaffected"
      type = "struct<s3Bucket:struct<arn:string,name:string,createdAt:string,owner:struct<displayName:string,id:string>,tags:array<string>,defaultServerSideEncryption:struct<encryptionType:string,kmsMasterKeyId:string>,publicAccess:struct<permissionConfiguration:struct<bucketLevelPermissions:struct<accessControlList:struct<allowsPublicReadAccess:boolean,allowsPublicWriteAccess:boolean>,bucketPolicy:struct<allowsPublicReadAccess:boolean,allowsPublicWriteAccess:boolean>,blockPublicAccess:struct<ignorePublicAcls:boolean,restrictPublicBuckets:boolean,blockPublicAcls:boolean,blockPublicPolicy:boolean>>,accountLevelPermissions:struct<blockPublicAccess:struct<ignorePublicAcls:boolean,restrictPublicBuckets:boolean,blockPublicAcls:boolean,blockPublicPolicy:boolean>>>,effectivePermission:string>>,s3Object:struct<bucketArn:string,key:string,path:string,extension:string,lastModified:string,eTag:string,serverSideEncryption:struct<encryptionType:string,kmsMasterKeyId:string>,size:string,storageClass:string,tags:array<string>,embeddedFileDetails:struct<filePath:string,fileExtension:string,fileSize:string,fileLastModified:string>,publicAccess:boolean>>"
    }

    columns {
      name = "schemaversion"
      type = "string"
    }

    columns {
      name = "severity"
      type = "struct<description:string,score:int>"
    }

    columns {
      name = "title"
      type = "string"
    }

    columns {
      name = "type"
      type = "string"
    }

    columns {
      name = "updatedat"
      type = "string"
    }
  }
}


resource "aws_athena_workgroup" "macie" {
  name = "macie"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location       = "s3://${module.macie_s3_bucket.bucket_name}/athena-results/"
      expected_bucket_owner = data.aws_caller_identity.current.account_id

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
      acl_configuration {
        s3_acl_option = "BUCKET_OWNER_FULL_CONTROL"
      }
    }

    engine_version {
      selected_engine_version = "Athena engine version 3"
    }
  }
}


#TODO setup alerting so finding will open an incident
#TODO setup alarm on data key decryption?
