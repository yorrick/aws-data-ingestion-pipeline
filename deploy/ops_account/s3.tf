locals {
  artifacts_bucket_prefix = "phxlabs-${var.account_name}-telemetry-artifacts"
}

module "us-east-1_telemetry_artifacts" {
  source                 = "../modules/artifacts-s3-bucket"
  bucket_prefix          = local.artifacts_bucket_prefix
  providers = {
    aws = aws.us-east-1
  }
}

TODO block public account was not set at account level but it should
SAME FOR MASTER ACCOUNT!

#        resource "aws_s3_account_public_access_block" "example" {
#  block_public_acls   = true
#  block_public_policy = true
#  ignore_public_acls  = true
#  restrict_public_buckets = true
#}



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
                "s3:ListBucket",
            ],
            "Resource": [
                module.us-east-1_telemetry_artifacts.bucket_arn,
                "${module.us-east-1_telemetry_artifacts.bucket_arn}/artifacts/*",
            ],
            "Effect": "Allow",
            "Condition": {
                "StringEquals": {
                    "aws:PrincipalOrgID": var.org_id
                }
            }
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
