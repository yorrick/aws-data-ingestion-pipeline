
resource "aws_cloudformation_stack_set" "provision_ssm_automation_read_only_role" {
  name          = "provision-ssm-automation-read-only-role"
  # copied from https://docs.aws.amazon.com/incident-manager/latest/userguide/incident-manager-cross-account-cross-region.html
  template_body = templatefile("${path.module}/provision_ssm_automation_read_only_role.json", {})
  description = "Provision SSM Automation Read Only Role"

  auto_deployment {
    enabled = true
    retain_stacks_on_account_removal = true
  }

  permission_model = "SERVICE_MANAGED"

  operation_preferences {
    max_concurrent_count = 1
  }

  parameters = {
    # comma delimited list of account ids
    OrganizationAccountIds = join(",", concat(
      [var.ops_account_id],
      aws_organizations_organizational_unit.client_facing_products.accounts[*].id,
      aws_organizations_organizational_unit.phoenix_facing_products.accounts[*].id,
      aws_organizations_organizational_unit.liveops_facing_products.accounts[*].id,
    ))
  }

  capabilities = [
    "CAPABILITY_NAMED_IAM",
  ]

  # workaround for https://github.com/hashicorp/terraform-provider-aws/issues/23464
  lifecycle {
    ignore_changes = [
        administration_role_arn
    ]
  }
}

resource "aws_cloudformation_stack_set_instance" "provision_ssm_automation_read_only_role" {
  deployment_targets {
    # removing OUs has no effect because of a bug in TF https://github.com/hashicorp/terraform-provider-aws/issues/25253
    # but this should not affect us since we're not going to remove OUs
    organizational_unit_ids = [
      aws_organizations_organizational_unit.liveops_facing_products.id,
      aws_organizations_organizational_unit.phoenix_facing_products.id,
      aws_organizations_organizational_unit.client_facing_products.id
    ]
  }

  region         = var.terraform_backend_region
  stack_set_name = aws_cloudformation_stack_set.provision_ssm_automation_read_only_role.name
}



resource "aws_cloudformation_stack_set" "provision_ssm_automation_execution_role" {
  name          = "provision-ssm-automation-execution-role"
  # copied from https://docs.aws.amazon.com/incident-manager/latest/userguide/incident-manager-cross-account-cross-region.html
  template_body = templatefile("${path.module}/provision_ssm_automation_execution_role.yml", {})
  description = "Provision SSM Automation Execution Role"

  auto_deployment {
    enabled = true
    retain_stacks_on_account_removal = true
  }

  permission_model = "SERVICE_MANAGED"

  operation_preferences {
    max_concurrent_count = 1
  }

  parameters = {
    AdminAccountId = var.ops_account_id
    OrganizationID = data.aws_organizations_organization.org.id
  }

  capabilities = [
    "CAPABILITY_NAMED_IAM",
  ]

  # workaround for https://github.com/hashicorp/terraform-provider-aws/issues/23464
  lifecycle {
    ignore_changes = [
        administration_role_arn
    ]
  }
}

resource "aws_cloudformation_stack_set_instance" "provision_ssm_automation_execution_role" {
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
  stack_set_name = aws_cloudformation_stack_set.provision_ssm_automation_execution_role.name
}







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

module "provision_vpc_default_security_group_closed" {
  source = "../modules/cloudformation-stack-set"

  cloudformation_stack_set_name = "provision-vpc-default-security-group-closed"
  cloudformation_stack_set_description = "Provision rule that check that VPC default security group is closed"
  cloudformation_template_body = templatefile("${path.module}/provision_vpc_default_security_group_closed.yml", {})

  deploy_to_management_account = true
  # go down one level to children so deleted accounts (that are attached to the root) are not used
  organizational_unit_ids = data.aws_organizations_organizational_units.org_units.children.*.id

  target_regions = [
    # TODO add all regions
    data.aws_region.main.name
  ]

  capabilities = [
    "CAPABILITY_IAM",
    "CAPABILITY_NAMED_IAM",
  ]
}
