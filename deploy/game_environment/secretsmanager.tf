module "terraform_info_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/TERRAFORM_INFO"
  replica_region = data.aws_region.backup.name

  kms_key_id = aws_kms_alias.secrets_manager.arn
  read_ou_paths = [local.operations_ou_path]
  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "analytics_info_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/ANALYTICS_INFO"
  replica_region = data.aws_region.backup.name

  secret_string_init = jsonencode(var.allow_analytics_qs_access)
  kms_key_id = aws_kms_alias.secrets_manager.arn
  read_roles = ["arn:aws:iam::${var.analytics_account_id}:root"]
  update_when_secret_changes = true

  tags = {
    application = "hydra-telemetry-aws-analytics"
  }
}

module "ingest_api_app_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/INGEST_APP_INFO"
  replica_region = data.aws_region.backup.name

  kms_key_id = aws_kms_alias.secrets_manager.arn
  read_ou_paths = [local.operations_ou_path]
  write_roles = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

module "processing_app_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/PROCESSING_APP_INFO"
  replica_region = data.aws_region.backup.name

  kms_key_id = aws_kms_alias.secrets_manager.arn
  read_roles = var.create_ecs_resources ? [module.dbt_processing[0].dbt_execution_role_arn] : []
  read_ou_paths = [local.operations_ou_path]
  write_roles = [data.terraform_remote_state.game_account.outputs.github_actions_role_arn]

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}

# TODO make sure this is only readable by the processing app and admin
module "hash_salts_secret" {
  source = "../modules/secret-manager-secret"
  secret_name = "/environment/${var.environment_name}/hash_salts"
  replica_region = data.aws_region.backup.name

  kms_key_id = aws_kms_alias.ingest_app_data_hashing.arn
  read_roles = [aws_iam_role.telemetry_lambda.arn]
  read_ou_paths = []
  write_roles = [aws_iam_role.telemetry_lambda.arn]

  tags = {
    application = "hydra-telemetry-aws-processing"
  }
}
