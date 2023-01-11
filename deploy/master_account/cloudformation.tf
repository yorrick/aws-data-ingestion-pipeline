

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
      aws_organizations_organizational_unit.products_dev.id,
      aws_organizations_organizational_unit.products_prod.id
    ]
  }

  # we only use us-east-1 for Terraform backend
  region         = "us-east-1"
  stack_set_name = aws_cloudformation_stack_set.provision_ops_buckets.name
}
