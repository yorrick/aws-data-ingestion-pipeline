data "aws_caller_identity" "current" {}
data "aws_organizations_organizational_units" "org_units" {
  parent_id = var.root_ou_id
}

data "aws_organizations_organization" "organization" {}

data "aws_region" "main" {
  provider = aws.main
}

data "aws_region" "backup" {
  provider = aws.backup
}

data "aws_region" "ca-central-1" {
  provider = aws.ca-central-1
}

locals {
  liveops_facing_ou_id = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.id if lower(ou.name) == "liveops facing products"][0]

  phoenix_facing_ou_id = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.id if lower(ou.name) == "phoenix facing products"][0]

  client_facing_ou_id = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.id if lower(ou.name) == "client facing products"][0]

  security_ou_id = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.id if lower(ou.name) == "security"][0]

  operations_ou_id = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.id if lower(ou.name) == "operations"][0]


  liveops_facing_products_ou_arn = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.arn if lower(ou.name) == "liveops facing products"][0]

  client_facing_products_ou_arn = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.arn if lower(ou.name) == "client facing products"][0]

  phoenix_facing_products_ou_arn = [for ou in data.aws_organizations_organizational_units.org_units.children: ou.arn if lower(ou.name) == "phoenix facing products"][0]
}

data "external" "liveops_facing_accounts" {
#  data.aws_organizations_organization.organization is broken because of https://github.com/hashicorp/terraform-provider-aws/issues/18590
  program = ["bash", "-c", "aws organizations list-accounts-for-parent --parent-id ${local.liveops_facing_ou_id} | jq '.Accounts | map({key: .Id, value: .Name}) | from_entries'"]
}

data "external" "phoenix_facing_accounts" {
#  data.aws_organizations_organization.organization is broken because of https://github.com/hashicorp/terraform-provider-aws/issues/18590
  program = ["bash", "-c", "aws organizations list-accounts-for-parent --parent-id ${local.phoenix_facing_ou_id} | jq '.Accounts | map({key: .Id, value: .Name}) | from_entries'"]
}

data "external" "client_facing_accounts" {
#  data.aws_organizations_organization.organization is broken because of https://github.com/hashicorp/terraform-provider-aws/issues/18590
  program = ["bash", "-c", "aws organizations list-accounts-for-parent --parent-id ${local.client_facing_ou_id} | jq '.Accounts | map({key: .Id, value: .Name}) | from_entries'"]
}

data "external" "security_accounts" {
#  data.aws_organizations_organization.organization is broken because of https://github.com/hashicorp/terraform-provider-aws/issues/18590
  program = ["bash", "-c", "aws organizations list-accounts-for-parent --parent-id ${local.security_ou_id} | jq '.Accounts | map({key: .Id, value: .Name}) | from_entries'"]
}

data "aws_iam_roles" "sso_admin" {
  name_regex  = "AWSReservedSSO_AWSAdministratorAccess_.*"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}
