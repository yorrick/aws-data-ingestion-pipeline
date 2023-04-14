data "aws_caller_identity" "current" {}
data "aws_region" "main_region" {}

data "aws_region" "backup_region" {
  provider = aws.backup
}

data "aws_iam_roles" "sso_admin" {
  name_regex  = "AWSReservedSSO_AWSAdministratorAccess_.*"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}
