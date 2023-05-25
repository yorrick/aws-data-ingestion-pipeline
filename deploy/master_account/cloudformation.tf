

resource "aws_cloudformation_stack_set" "provision_ops_buckets" {
  name          = "provision-ops-buckets"
  template_body = templatefile("${path.module}/provision_ops_buckets.yml", {})
  description = "Provision Ops Buckets to be used as Terraform backend"

  auto_deployment {
    enabled = true
    retain_stacks_on_account_removal = true
  }

  permission_model = "SERVICE_MANAGED"

  operation_preferences {
    max_concurrent_count = 1
  }

  # workaround for https://github.com/hashicorp/terraform-provider-aws/issues/23464
  lifecycle {
    ignore_changes = [
        administration_role_arn
    ]
  }
}

resource "aws_cloudformation_stack_set_instance" "provision_ops_buckets" {
  deployment_targets {
    # removing OUs has no effect because of a bug in TF https://github.com/hashicorp/terraform-provider-aws/issues/25253
    # but this should not affect us since we're not going to remove OUs
    organizational_unit_ids = [
      aws_organizations_organizational_unit.operations.id,
      aws_organizations_organizational_unit.liveops_facing_products.id,
      aws_organizations_organizational_unit.phoenix_facing_products.id,
      aws_organizations_organizational_unit.client_facing_products.id
    ]
  }

  region         = var.terraform_backend_region
  stack_set_name = aws_cloudformation_stack_set.provision_ops_buckets.name
}






module "provision_iam_password_policy" {
  source = "../modules/cloudformation-stack-set"

  cloudformation_stack_set_name = "provision-iam-password-policy"
  cloudformation_stack_set_description = "Provision IAM password policy"
  cloudformation_template_body = templatefile("${path.module}/provision_iam_password_policy.yml", {})
  parameters = {
    MaxPasswordAge = 90
    MinimumPasswordLength = 14
    PasswordReusePrevention = 24
    RequireLowercaseCharacters = true
    RequireNumbers = true
    RequireSymbols = true
    RequireUppercaseCharacters = true
  }

  deploy_to_management_account = true
  # go down one level to children so deleted accounts (that are attached to the root) are not used
  organizational_unit_ids = data.aws_organizations_organizational_units.org_units.children.*.id
  # target main region only since IAM password policy is a global resource
  target_regions = [data.aws_region.main.name]

  capabilities = [
    "CAPABILITY_IAM",
    "CAPABILITY_NAMED_IAM",
  ]
}

## stock for root account (StackSets are not deployed to root account)
#resource "aws_cloudformation_stack" "provision_iam_password_policy" {
#  name          = "provision-iam-password-policy-for-management-account"
#  template_body = templatefile("${path.module}/provision_iam_password_policy.yml", {})
#
#  capabilities = [
#    "CAPABILITY_IAM",
#    "CAPABILITY_NAMED_IAM",
#  ]
#
#  parameters = local.parameters
#}
#
#resource "aws_cloudformation_stack_set" "provision_iam_password_policy" {
#  name          = "provision-iam-password-policy"
#  template_body = templatefile("${path.module}/provision_iam_password_policy.yml", {})
#  description = "Provision IAM password policy"
#
#  capabilities = [
#    "CAPABILITY_IAM",
#    "CAPABILITY_NAMED_IAM",
#  ]
#
#  parameters = local.parameters
#
#  auto_deployment {
#    # when an account is created this stack will be created as well
#    enabled = true
#    retain_stacks_on_account_removal = false
#  }
#
#  permission_model = "SERVICE_MANAGED"
#
#  operation_preferences {
#    # sequential deployment
#    max_concurrent_count = 1
#    failure_tolerance_count = 0
#  }
#
#  # workaround for https://github.com/hashicorp/terraform-provider-aws/issues/23464
#  lifecycle {
#    ignore_changes = [
#        administration_role_arn
#    ]
#  }
#}
#
#resource "aws_cloudformation_stack_set_instance" "provision_iam_password_policy" {
#  deployment_targets {
#    # removing OUs has no effect because of a bug in TF https://github.com/hashicorp/terraform-provider-aws/issues/25253
#    # but this should not affect us since we're not going to remove OUs
#    # The other option is to target individual accounts but that would require an extra apply step when creating new accounts
#    # go down one level to children so deleted accounts (that are attached to the root) are not used
#    organizational_unit_ids = data.aws_organizations_organizational_units.org_units.children.*.id
#  }
#
#  # target main region only since IAM password policy is a global resource
#  region         = data.aws_region.main.name
#  stack_set_name = aws_cloudformation_stack_set.provision_iam_password_policy.name
#}
