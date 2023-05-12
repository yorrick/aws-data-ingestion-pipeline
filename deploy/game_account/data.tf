data "aws_caller_identity" "current" {}
data "aws_region" "main" {
  provider = aws.main
}
data "aws_region" "backup" {
  provider = aws.backup
}
data "aws_organizations_organization" "current" {}
