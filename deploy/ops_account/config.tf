# Those rules come from https://docs.aws.amazon.com/managedservices/latest/userguide/scp-library-compliance.html
resource "aws_config_organization_managed_rule" "iam_password_policy" {
  name            = "IAM_PASSWORD_POLICY"
  rule_identifier = "IAM_PASSWORD_POLICY"

  input_parameters = jsonencode(
    {
      MinimumPasswordLength = "14"
      PasswordReusePrevention = "3"
      RequireLowercaseCharacters = "true"
      RequireNumbers = "true"
      RequireSymbols = "true"
      RequireUppercaseCharacters = "true"
    }
  )
}

resource "aws_config_organization_managed_rule" "incoming_ssh_disabled" {
  name            = "INCOMING_SSH_DISABLED"
  rule_identifier = "INCOMING_SSH_DISABLED"
}

resource "aws_config_organization_managed_rule" "s3_bucket_acl_prohibited" {
  name            = "S3_BUCKET_ACL_PROHIBITED"
  rule_identifier = "S3_BUCKET_ACL_PROHIBITED"
}

resource "aws_config_organization_managed_rule" "s3_account_level_public_access_blocks" {
  name            = "S3_ACCOUNT_LEVEL_PUBLIC_ACCESS_BLOCKS"
  rule_identifier = "S3_ACCOUNT_LEVEL_PUBLIC_ACCESS_BLOCKS"
}

resource "aws_config_organization_managed_rule" "s3_bucket_level_public_access_prohibited" {
  name            = "S3_BUCKET_LEVEL_PUBLIC_ACCESS_PROHIBITED"
  rule_identifier = "S3_BUCKET_LEVEL_PUBLIC_ACCESS_PROHIBITED"
}

resource "aws_config_organization_managed_rule" "s3_bucket_server_side_encryption_enabled" {
  name            = "S3_BUCKET_SERVER_SIDE_ENCRYPTION_ENABLED"
  rule_identifier = "S3_BUCKET_SERVER_SIDE_ENCRYPTION_ENABLED"
}

resource "aws_config_organization_managed_rule" "iam_root_access_key_check" {
  name            = "IAM_ROOT_ACCESS_KEY_CHECK"
  rule_identifier = "IAM_ROOT_ACCESS_KEY_CHECK"
}

resource "aws_config_organization_managed_rule" "ec2_instance_managed_by_ssm" {
  name            = "EC2_INSTANCE_MANAGED_BY_SSM"
  rule_identifier = "EC2_INSTANCE_MANAGED_BY_SSM"
}

resource "aws_config_organization_managed_rule" "iam_user_unused_credentials_check" {
  name            = "IAM_USER_UNUSED_CREDENTIALS_CHECK"
  rule_identifier = "IAM_USER_UNUSED_CREDENTIALS_CHECK"

  input_parameters = jsonencode(
    {
      maxCredentialUsageAge = "90"
    }
  )
}

# This is crucial as unawareness around CMK deletion can lead to data being unrecoverable
resource "aws_config_organization_managed_rule" "kms_cmk_not_scheduled_for_deletion" {
  name            = "KMS_CMK_NOT_SCHEDULED_FOR_DELETION"
  rule_identifier = "KMS_CMK_NOT_SCHEDULED_FOR_DELETION"
}








resource "aws_config_organization_managed_rule" "s3_bucket_logging_enabled" {
  name            = "S3_BUCKET_LOGGING_ENABLED"
  rule_identifier = "S3_BUCKET_LOGGING_ENABLED"
  excluded_accounts = concat(
    keys(data.external.liveops_facing_accounts.result),
    keys(data.external.security_accounts.result),
  )
}

resource "aws_config_organization_managed_rule" "s3_bucket_versioning_enabled" {
  name            = "S3_BUCKET_VERSIONING_ENABLED"
  rule_identifier = "S3_BUCKET_VERSIONING_ENABLED"
  excluded_accounts = concat(
    keys(data.external.liveops_facing_accounts.result),
    keys(data.external.security_accounts.result),
  )
}

#Does not fit our needs, since if retention is "Never expire" it will be compliant

#resource "aws_config_organization_managed_rule" "cw_loggroup_retention_period_check" {
#  name            = "CW_LOGGROUP_RETENTION_PERIOD_CHECK"
#  rule_identifier = "CW_LOGGROUP_RETENTION_PERIOD_CHECK"
#  excluded_accounts = concat(
#    keys(data.external.liveops_facing_accounts.result),
#    keys(data.external.security_accounts.result),
#  )
#}


#resource "aws_config_organization_managed_rule" "cloudwatch_log_group_encrypted" {
#  name            = "CLOUDWATCH_LOG_GROUP_ENCRYPTED"
#  rule_identifier = "CLOUDWATCH_LOG_GROUP_ENCRYPTED"
#  excluded_accounts = concat(
#    keys(data.external.liveops_facing_accounts.result),
#    keys(data.external.security_accounts.result),
#  )
#}



# TODO
# Principles for GDRP
# - not sure: data must be encrypted at rest (not sure about in transit)
# - data retention must be justified => log groups retention periods must be set
# - data must only be accessible by authorized users
# - data access must be logged
# - Use keyed-hash function to obfuscate PII info (https://korniichuk.medium.com/keyed-hash-9acd92549832)
# - Use https://aws.amazon.com/blogs/aws/protect-sensitive-data-with-amazon-cloudwatch-logs/ to obfuscate sensitive data in logs

# Athena logs with Cloudtrail? https://docs.aws.amazon.com/athena/latest/ug/security-logging-monitoring.html Should be ok. Nice thing is, we can get SQL from .requestParameters.queryString in CT, along with .responseElements.queryExecutionId that allows us to get the query result in <bucket>/athena-results/
# Make sure retention periods are set on all log groups





resource "aws_config_configuration_aggregator" "organization" {
  depends_on = [aws_iam_role_policy_attachment.organization]

  name = "organization-aggregator"

  organization_aggregation_source {
    # all regions since getting the list of authorized regions in Control Tower is not supported
    # (and also sits in master account so unless ops account becomes the delegated admin for Organizations, it won't work)
    all_regions = true
    role_arn    = aws_iam_role.config_aggregator_role.arn
  }
}

data "aws_iam_policy_document" "config_aggregator_policy" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "config_aggregator_role" {
  name               = "config_aggregator_role"
  assume_role_policy = data.aws_iam_policy_document.config_aggregator_policy.json
}

resource "aws_iam_role_policy_attachment" "organization" {
  role       = aws_iam_role.config_aggregator_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSConfigRoleForOrganizations"
}
