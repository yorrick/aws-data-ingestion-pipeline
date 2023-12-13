
# Central config is now used but nor supported by Terraform AWS provider yet
# https://aws.amazon.com/blogs/security/introducing-new-central-configuration-capabilities-in-aws-security-hub/
resource "aws_securityhub_organization_configuration" "config" {
  auto_enable = false
  # Enables
  # FSBP AWS Foundational Security Best Practices v1.0.0
  # and
  # CIS AWS Foundations Benchmark v1.2.0
  auto_enable_standards = "NONE"
}

# those 2 are not needed if auto_enable_standards = "DEFAULT"
#resource "aws_securityhub_standards_subscription" "aws_foundational_security_best_practices_1_0_0" {
#  standards_arn = "arn:aws:securityhub:${data.aws_region.main.name}::standards/aws-foundational-security-best-practices/v/1.0.0"
#}
#
#resource "aws_securityhub_standards_subscription" "cis_aws_foundations_benchmark_1_2_0" {
#  standards_arn = "arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.2.0"
#}

resource "aws_securityhub_finding_aggregator" "aggregator" {
  linking_mode = "ALL_REGIONS"
}


# Check https://docs.aws.amazon.com/securityhub/latest/userguide/controls-to-disable.html for more info on controls to disable

#locals {
#  hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason = "We do not have a hardware MFA device for the root user, MFA is handled through 1Password for now"
#}
#
#resource "aws_securityhub_standards_control" "cis_hardware_mfa_should_be_enabled_for_the_root_user_main" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:control/cis-aws-foundations-benchmark/v/1.2.0/1.14"
#  control_status        = "ENABLED"
##  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.main
#}
#
#resource "aws_securityhub_standards_control" "cis_hardware_mfa_should_be_enabled_for_the_root_user_backup" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.backup.name}:${data.aws_caller_identity.current.account_id}:control/cis-aws-foundations-benchmark/v/1.2.0/1.14"
#  control_status        = "ENABLED"
##  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.backup
#}
#
#resource "aws_securityhub_standards_control" "cis_hardware_mfa_should_be_enabled_for_the_root_user_ca-central-1" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.ca-central-1.name}:${data.aws_caller_identity.current.account_id}:control/cis-aws-foundations-benchmark/v/1.2.0/1.14"
#  control_status        = "ENABLED"
##  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.ca-central-1
#}
#
#
#
#resource "aws_securityhub_standards_control" "fsbp_hardware_mfa_should_be_enabled_for_the_root_user" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"
#  control_status        = "ENABLED"
##  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.main
#}
#
#resource "aws_securityhub_standards_control" "fsbp_hardware_mfa_should_be_enabled_for_the_root_user_backup" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.backup.name}:${data.aws_caller_identity.current.account_id}:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"
#  control_status        = "DISABLED"
#  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.backup
#}
#
#resource "aws_securityhub_standards_control" "fsbp_hardware_mfa_should_be_enabled_for_the_root_user_ca-central-1" {
#  standards_control_arn = "arn:aws:securityhub:${data.aws_region.ca-central-1.name}:${data.aws_caller_identity.current.account_id}:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6"
#  control_status        = "DISABLED"
#  disabled_reason       = local.hardware_mfa_should_be_enabled_for_the_root_user_disabled_reason
#
#  provider = aws.ca-central-1
#}
