data "aws_region" "main" {}
data "aws_region" "us-west-2" {
  provider = aws.us-west-2
}
data "aws_caller_identity" "current" {}
data "aws_organizations_organization" "org" {}
data "aws_organizations_organizational_units" "org_units" {
  parent_id = data.aws_organizations_organization.org.roots.0.id
}
