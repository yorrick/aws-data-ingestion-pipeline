# All parameters under "/environment/${var.environment_name}/deployment/" are useful to keep track of that is provisioned in the environment

resource "aws_ssm_parameter" "create_redshift_resources_output" {
  name  = "/environment/${var.environment_name}/provisioned/CREATE_REDSHIFT_RESOURCES"
  type  = "String"
  value = var.create_redshift_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_airflow_resources_output" {
  name  = "/environment/${var.environment_name}/provisioned/CREATE_AIRFLOW_RESOURCES"
  type  = "String"
  value = var.create_airflow_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "create_ecs_resources_output" {
  name  = "/environment/${var.environment_name}/provisioned/CREATE_ECS_RESOURCES"
  type  = "String"
  value = var.create_ecs_resources

  tags = {
    tf_workspace = terraform.workspace
  }
}
