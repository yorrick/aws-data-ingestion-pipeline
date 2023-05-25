# stock for management account (StackSets are not deployed to root account)
resource "aws_cloudformation_stack" "management_account_stack" {
  count         = var.deploy_to_management_account ? 1 : 0
  name          = "${var.cloudformation_stack_set_name}-for-management-account"
  template_body = var.cloudformation_template_body

  capabilities = var.capabilities
  parameters = var.parameters
}

resource "aws_cloudformation_stack_set" "stack_set" {
  name          = var.cloudformation_stack_set_name
  template_body = var.cloudformation_template_body
  description = var.cloudformation_stack_set_description

  capabilities = var.capabilities
  parameters = var.parameters

  auto_deployment {
    # when an account is created this stack will be created as well
    enabled = true
    retain_stacks_on_account_removal = false
  }

  permission_model = "SERVICE_MANAGED"

  operation_preferences {
    # sequential deployment
    max_concurrent_count = 1
    failure_tolerance_count = 0
  }

  # workaround for https://github.com/hashicorp/terraform-provider-aws/issues/23464
  lifecycle {
    ignore_changes = [
        administration_role_arn
    ]
  }
}

resource "aws_cloudformation_stack_set_instance" "instances" {
  for_each = toset(var.target_regions)

  deployment_targets {
    # removing OUs has no effect because of a bug in TF https://github.com/hashicorp/terraform-provider-aws/issues/25253
    # but this should not affect us since we're not going to remove OUs
    # The other option is to target individual accounts but that would require an extra apply step when creating new accounts
    organizational_unit_ids = var.organizational_unit_ids
  }

  region         = each.value
  stack_set_name = aws_cloudformation_stack_set.stack_set.name
}
