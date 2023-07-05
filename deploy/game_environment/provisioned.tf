# All parameters under "/environment/${var.environment_name}/deployment/" are useful to keep track of that is provisioned in the environment

module "create_redshift_resources_output" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/provisioned/CREATE_REDSHIFT_RESOURCES",
    "/environment/${var.environment_name}/outputs/CREATE_REDSHIFT_RESOURCES",
    "/environment/${var.environment_name}/terraform_variables/create_redshift_resources",
  ]

  value = var.create_redshift_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "create_airflow_resources_output" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/provisioned/CREATE_AIRFLOW_RESOURCES",
    "/environment/${var.environment_name}/outputs/CREATE_AIRFLOW_RESOURCES",
    "/environment/${var.environment_name}/terraform_variables/create_airflow_resources",
  ]

  value = var.create_airflow_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "create_ecs_resources_output" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/provisioned/CREATE_ECS_RESOURCES",
    "/environment/${var.environment_name}/outputs/CREATE_ECS_RESOURCES",
    "/environment/${var.environment_name}/terraform_variables/create_ecs_resources",
  ]

  value = var.create_ecs_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "create_canaries_output" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/provisioned/CREATE_CANARIES",
    "/environment/${var.environment_name}/outputs/CREATE_CANARIES",
    "/environment/${var.environment_name}/terraform_variables/create_canaries",
  ]

  value = var.create_canaries

  tags = {
    tf_workspace = terraform.workspace
  }
}

module "kms_key_alias_for_data_encryption" {
  source = "../modules/export"
  names = [
    "/environment/${var.environment_name}/outputs/KMS_KEY_ALIAS_FOR_DATA_ENCRYPTION",
  ]

  value = aws_kms_alias.ingest_app_data_encryption.arn

  tags = {
    tf_workspace = terraform.workspace
  }
}
