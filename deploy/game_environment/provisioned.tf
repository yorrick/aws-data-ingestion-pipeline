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

resource "aws_ssm_parameter" "apply_utc_timestamp" {
  name  = "/environment/${var.environment_name}/provisioned/APPLY_UTC_TIMESTAMP"
  type  = "String"
  value = var.apply_utc_timestamp

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "apply_username" {
  name  = "/environment/${var.environment_name}/provisioned/APPLY_USERNAME"
  type  = "String"
  value = var.apply_username

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "apply_git_commit_hash" {
  name  = "/environment/${var.environment_name}/provisioned/APPLY_GIT_COMMIT_HASH"
  type  = "String"
  value = var.apply_git_commit_hash

  tags = {
    tf_workspace = terraform.workspace
  }
}

resource "aws_ssm_parameter" "apply_git_latest_tag" {
  name  = "/environment/${var.environment_name}/provisioned/APPLY_GIT_LATEST_TAG"
  type  = "String"
  value = var.apply_git_latest_tag

  tags = {
    tf_workspace = terraform.workspace
  }
}
