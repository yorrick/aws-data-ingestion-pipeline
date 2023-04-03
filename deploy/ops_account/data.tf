data "aws_caller_identity" "current" {}
data "aws_organizations_organizational_units" "org_units" {
  parent_id = var.root_ou_id
}
