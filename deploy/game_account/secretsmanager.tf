locals {
  environment_names_secret_name = "/environments"
  operations_ou_path = "${data.aws_organizations_organization.current.id}/*/${var.operation_ou_id}/*"
}

module "analytics_info_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = local.environment_names_secret_name
  kms_key_id = aws_kms_alias.secrets_manager.arn
  read_ou_paths = [local.operations_ou_path]

  tags = {
    tf_workspace = terraform.workspace
  }
}
