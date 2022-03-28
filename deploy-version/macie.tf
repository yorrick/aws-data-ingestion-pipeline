# Use this if Macie has not been enabled yet
#resource "aws_macie2_account" "telemetry_poc" {
#  finding_publishing_frequency = "FIFTEEN_MINUTES"
#  status                       = "ENABLED"
#}


resource "aws_macie2_classification_job" "telemetry_poc" {
  job_type = "ONE_TIME"
  name     = "${terraform.workspace} Bronze data inspection"

  s3_job_definition {
    bucket_definitions {
      account_id = data.aws_caller_identity.current.account_id
      buckets    = [aws_s3_bucket.telemetry_poc.bucket]
    }

#    scoping {
#      includes {
#        and {
#          simple_scope_term {
#            Prefixes = "events-partitioned/"
#          }
#        }
#      }
#    }
  }

  sampling_percentage = 100

#  depends_on = [aws_macie2_account.telemetry_poc]

#  tags = {
#    tf_workspace = terraform.workspace
#  }
}