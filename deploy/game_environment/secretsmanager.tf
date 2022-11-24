module "terraform_info_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/TERRAFORM_INFO"
  kms_key_id = aws_kms_alias.secrets_manager.arn
  ops_role_arn = local.ops_role_arn
  tags = {
    tf_workspace = terraform.workspace
  }
}

module "ingest_api_app_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/INGEST_APP_INFO"
  kms_key_id = aws_kms_alias.secrets_manager.arn
  ops_role_arn = local.ops_role_arn
  github_actions_role_arn = data.terraform_remote_state.game_account.outputs.github_actions_role_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "processing_app_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/PROCESSING_APP_INFO"
  kms_key_id = aws_kms_alias.secrets_manager.arn
  ops_role_arn = local.ops_role_arn
  github_actions_role_arn = data.terraform_remote_state.game_account.outputs.github_actions_role_arn

  tags = {
    tf_workspace = terraform.workspace
  }
}
