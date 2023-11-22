output "environment_name" {
  value = var.environment_name
}

resource "aws_ssm_parameter" "output_environment_name" {
  name  = "/environment/${var.environment_name}/outputs/ENVIRONMENT_NAME"
  type  = "String"
  value = var.environment_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "output_product_name" {
  value = var.product_name
}

resource "aws_ssm_parameter" "output_product_name" {
  name  = "/environment/${var.environment_name}/outputs/PRODUCT_NAME"
  type  = "String"
  value = var.product_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

locals {
  dbt_select = "${var.dbt_whitelabel ? "tag:whitelabel " : ""}tag:${var.product_name} tag:${data.terraform_remote_state.game_account.outputs.account_name}"
}

output "dbt_select" {
  value = local.dbt_select
}

resource "aws_ssm_parameter" "dbt_select" {
  name  = "/environment/${var.environment_name}/outputs/DBT_SELECT"
  type  = "String"
  value = local.dbt_select

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "dbt_whitelabel_output" {
  name  = "/environment/${var.environment_name}/outputs/DBT_WHITELABEL"
  type  = "String"
  value = var.dbt_whitelabel

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "output_account_type" {
  value = var.account_type
}

resource "aws_ssm_parameter" "output_account_type" {
  name  = "/environment/${var.environment_name}/outputs/ACCOUNT_TYPE"
  type  = "String"
  value = var.account_type

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "environment_region" {
  value = var.environment_region
}

resource "aws_ssm_parameter" "environment_region" {
  name  = "/environment/${var.environment_name}/outputs/ENVIRONMENT_REGION"
  type  = "String"
  value = var.environment_region

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "region" {
  value = var.environment_region
}

resource "aws_ssm_parameter" "region" {
  name  = "/environment/${var.environment_name}/outputs/REGION"
  type  = "String"
  value = var.environment_region

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "api_id" {
  value = aws_api_gateway_rest_api.telemetry.id
}

resource "aws_ssm_parameter" "api_id" {
  name  = "/environment/${var.environment_name}/outputs/API_ID"
  type  = "String"
  value = aws_api_gateway_rest_api.telemetry.id

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "api_key" {
  value = aws_api_gateway_api_key.telemetry.value
  sensitive = true
}

resource "aws_ssm_parameter" "api_key" {
  name  = "/environment/${var.environment_name}/outputs/API_KEY"
  type  = "SecureString"
  value = aws_api_gateway_api_key.telemetry.value

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "bucket_name" {
  value = aws_s3_bucket.telemetry.bucket
}

resource "aws_ssm_parameter" "bucket_name" {
  name  = "/environment/${var.environment_name}/outputs/BUCKET_NAME"
  type  = "String"
  value = aws_s3_bucket.telemetry.bucket

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

resource "aws_ssm_parameter" "org_id" {
  name  = "/environment/${var.environment_name}/outputs/ORG_ID"
  type  = "String"
  value = data.aws_organizations_organization.current.id

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "backup_bucket_name" {
  value = var.s3_backups_enabled ? aws_s3_bucket.telemetry_backup[0].bucket : ""
}

resource "aws_ssm_parameter" "backup_bucket_name" {
  count = var.s3_backups_enabled ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/BACKUP_BUCKET_NAME"
  type  = "String"
  value = aws_s3_bucket.telemetry_backup[0].bucket

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "s3_backups_enabled" {
  value = var.s3_backups_enabled
}

output "kinesis_stream_name" {
  value = aws_kinesis_stream.telemetry.name
}

resource "aws_ssm_parameter" "kinesis_stream_name" {
  name  = "/environment/${var.environment_name}/outputs/KINESIS_STREAM_NAME"
  type  = "String"
  value = aws_kinesis_stream.telemetry.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "tf_workspace" {
  value = terraform.workspace
}

resource "aws_ssm_parameter" "tf_workspace" {
  name  = "/environment/${var.environment_name}/outputs/TF_WORKSPACE"
  type  = "String"
  value = terraform.workspace

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "glue_database_name" {
  value = aws_athena_database.telemetry.name
}

resource "aws_ssm_parameter" "glue_database_name" {
  name  = "/environment/${var.environment_name}/outputs/GLUE_DATABASE_NAME"
  type  = "String"
  value = aws_athena_database.telemetry.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "data_compression_format" {
  value = var.data_compression_format
}

resource "aws_ssm_parameter" "data_compression_format" {
  name  = "/environment/${var.environment_name}/outputs/DATA_COMPRESSION_FORMAT"
  type  = "String"
  value = var.data_compression_format

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "firehose_output_path" {
  value = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"
}

resource "aws_ssm_parameter" "firehose_output_path" {
  name  = "/environment/${var.environment_name}/outputs/FIREHOSE_OUTPUT_PATH"
  type  = "String"
  value = "s3://${aws_s3_bucket.telemetry.bucket}/${var.output_prefix}/"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "model_store_location" {
  value = aws_dynamodb_table.model_version.name
}

resource "aws_ssm_parameter" "model_store_location" {
  name  = "/environment/${var.environment_name}/outputs/MODEL_STORE_LOCATION"
  type  = "String"
  value = aws_dynamodb_table.model_version.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "api_stage_name" {
  value = aws_api_gateway_stage.telemetry.stage_name
}

resource "aws_ssm_parameter" "api_stage_name" {
  name  = "/environment/${var.environment_name}/outputs/API_STAGE_NAME"
  type  = "String"
  value = aws_api_gateway_stage.telemetry.stage_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "api_domain_name" {
  value = "${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com"
}

resource "aws_ssm_parameter" "api_domain_name" {
  name  = "/environment/${var.environment_name}/outputs/API_DOMAIN_NAME"
  type  = "String"
  value = "${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "vpc_id" {
  value = aws_vpc.main.id
}

resource "aws_ssm_parameter" "vpc_id" {
  name  = "/environment/${var.environment_name}/outputs/VPC_ID"
  type  = "String"
  value = aws_vpc.main.id

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "create_ecs_resources" {
  value = var.create_ecs_resources
}

output "create_airflow_resources" {
  value = var.create_airflow_resources
}

output "airflow_bucket_name" {
  value = var.create_airflow_resources ? aws_s3_bucket.telemetry_airflow[0].bucket: ""
}

resource "aws_ssm_parameter" "airflow_bucket_name" {
  count = var.create_airflow_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/AIRFLOW_BUCKET_NAME"
  type  = "String"
  value = aws_s3_bucket.telemetry_airflow[0].bucket

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "airflow_dag_path" {
  value = var.create_airflow_resources ? "s3://${aws_s3_bucket.telemetry_airflow[0].bucket}/${aws_mwaa_environment.telemetry_airflow[0].dag_s3_path}" : ""
}

resource "aws_ssm_parameter" "airflow_dag_path" {
  count = var.create_airflow_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/AIRFLOW_DAG_PATH"
  type  = "String"
  value = "s3://${aws_s3_bucket.telemetry_airflow[0].bucket}/${aws_mwaa_environment.telemetry_airflow[0].dag_s3_path}"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "airflow_webserver_url" {
  value = var.create_airflow_resources ? "https://${aws_mwaa_environment.telemetry_airflow[0].webserver_url}" : ""
}

resource "aws_ssm_parameter" "airflow_webserver_url" {
  count = var.create_airflow_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/AIRFLOW_WEBSERVER_URL"
  type  = "String"
  value = "https://${aws_mwaa_environment.telemetry_airflow[0].webserver_url}"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "airflow_environment_name" {
  value = var.create_airflow_resources ? aws_mwaa_environment.telemetry_airflow[0].name : ""
}

resource "aws_ssm_parameter" "airflow_environment_name" {
  count = var.create_airflow_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/AIRFLOW_ENVIRONMENT_NAME"
  type  = "String"
  value = aws_mwaa_environment.telemetry_airflow[0].name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "raw_api_endpoint" {
  value = "https://${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com/${aws_api_gateway_stage.telemetry.stage_name}"
}

resource "aws_ssm_parameter" "raw_api_endpoint" {
  name  = "/environment/${var.environment_name}/outputs/RAW_API_ENDPOINT"
  type  = "String"
  value = "https://${aws_api_gateway_rest_api.telemetry.id}.execute-api.${var.environment_region}.amazonaws.com/${aws_api_gateway_stage.telemetry.stage_name}"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "telemetry_api_latency_monitoring_period_in_seconds" {
  value = var.telemetry_api_latency_monitoring_period_in_seconds
}

output "create_redshift_resources" {
  value = var.create_redshift_resources
}

output "redshift_workgroup_name" {
  value = var.create_redshift_resources ? aws_redshiftserverless_workgroup.telemetry[0].workgroup_name : ""
}

resource "aws_ssm_parameter" "redshift_workgroup_name" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_WORKGROUP_NAME"
  type  = "String"
  value = aws_redshiftserverless_workgroup.telemetry[0].workgroup_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "redshift_namespace_name" {
  value = var.create_redshift_resources ? aws_redshiftserverless_namespace.telemetry[0].namespace_name : ""
}

resource "aws_ssm_parameter" "redshift_namespace_name" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_NAMESPACE_NAME"
  type  = "String"
  value = aws_redshiftserverless_namespace.telemetry[0].namespace_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


data "aws_iam_roles" "sql_client" {
  name_regex  = "AWSReservedSSO_SQLClient_.*"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}

output "redshift_iam_user_name" {
  value = length(data.aws_iam_roles.sql_client.names) > 0 ? tostring(tolist(data.aws_iam_roles.sql_client.names)[0]) : ""
}

resource "aws_ssm_parameter" "redshift_iam_user_name" {
  count = var.create_redshift_resources && length(data.aws_iam_roles.sql_client.names) > 0 ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_IAM_USER_NAME"
  type  = "String"
  value = tostring(tolist(data.aws_iam_roles.sql_client.names)[0])

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "redshift_iam_profile" {
  value = "${data.aws_caller_identity.current.account_id}_SQLClient"
}

resource "aws_ssm_parameter" "redshift_iam_profile" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_IAM_PROFILE"
  type  = "String"
  value = "${data.aws_caller_identity.current.account_id}_SQLClient"

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

locals {
  redshift_iam_endpoint = var.create_redshift_resources ? "jdbc:redshift:iam://redshift-serverless-${aws_redshiftserverless_workgroup.telemetry[0].workgroup_name}:${var.environment_region}/${aws_redshiftserverless_namespace.telemetry[0].namespace_name}" : ""
}

output "redshift_iam_endpoint" {
  value = local.redshift_iam_endpoint
}

resource "aws_ssm_parameter" "redshift_iam_endpoint" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_IAM_ENDPOINT"
  type  = "String"
  value = local.redshift_iam_endpoint

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}







output "redshift_data_studio_user_name" {
  value = var.redshift_data_studio_user_name
}

resource "aws_ssm_parameter" "redshift_data_studio_user_name" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_DATA_STUDIO_USER_NAME"
  type  = "String"
  value = var.redshift_data_studio_user_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "redshift_data_studio_user_password" {
  value = var.create_redshift_resources ? random_password.data_studio_user_password[0].result : ""
  sensitive = true
}

resource "aws_ssm_parameter" "redshift_data_studio_user_password" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_DATA_STUDIO_USER_PASSWORD"
  type  = "SecureString"
  value = random_password.data_studio_user_password[0].result

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

locals {
  redshift_data_studio_endpoint = var.create_redshift_resources ? "jdbc:redshift://${aws_redshiftserverless_workgroup.telemetry[0].workgroup_name}.${data.aws_caller_identity.current.account_id}.${var.environment_region}.redshift-serverless.amazonaws.com:5439/${aws_redshiftserverless_namespace.telemetry[0].namespace_name}" : ""
}

output "redshift_data_studio_endpoint" {
  value = local.redshift_data_studio_endpoint
}

resource "aws_ssm_parameter" "redshift_data_studio_endpoint" {
  count = var.create_redshift_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/REDSHIFT_DATA_STUDIO_ENDPOINT"
  type  = "String"
  value = local.redshift_data_studio_endpoint

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "athena_schema" {
  value = aws_athena_database.processed.name
}



module "athena_source_schema" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/outputs/ATHENA_SOURCE_SCHEMA"]
  value = aws_athena_database.telemetry.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "athena_schema" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/outputs/ATHENA_SCHEMA"]
  value = aws_athena_database.processed.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "athena_workgroup" {
  value = aws_athena_workgroup.telemetry.name
}

resource "aws_ssm_parameter" "athena_workgroup" {
  name  = "/environment/${var.environment_name}/outputs/ATHENA_WORKGROUP"
  type  = "String"
  value = aws_athena_workgroup.telemetry.name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}


output "artifacts_bucket_prefix" {
  value = var.artifacts_bucket_prefix
}

resource "aws_ssm_parameter" "artifacts_bucket_prefix" {
  name  = "/environment/${var.environment_name}/outputs/ARTIFACTS_BUCKET_PREFIX"
  type  = "String"
  value = var.artifacts_bucket_prefix

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "usage_plan_id" {
  value = aws_api_gateway_usage_plan.telemetry.id
}

output "hydra_usage_plan_id" {
  value = aws_api_gateway_usage_plan.hydra.id
}

resource "aws_ssm_parameter" "usage_plan_id" {
  name  = "/environment/${var.environment_name}/outputs/USAGE_PLAN_ID"
  type  = "String"
  value = aws_api_gateway_usage_plan.telemetry.id

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

locals {
  dbt_ecs_python_version_parts = var.create_ecs_resources ? split(":", module.dbt_processing[0].image) : []
}

resource "aws_ssm_parameter" "dbt_ecs_python_version" {
  count = var.create_ecs_resources ? 1 : 0
  name  = "/environment/${var.environment_name}/outputs/DBT_ECS_PYTHON_VERSION"
  type  = "String"
  value = local.dbt_ecs_python_version_parts[length(local.dbt_ecs_python_version_parts) - 1]

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

output "telemetry_api_subnet_cidr_blocks" {
  value = module.telemetry_api_subnet_cidr_blocks.network_cidr_blocks
}

module "model_lock_feature_flag_name" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/outputs/MODEL_LOCK_FEATURE_FLAG_NAME"]
  value = local.model_lock_feature_flag_name

  tags = {
    application = "hydra-telemetry-aws-global"
  }
}

module "hash_salt_secret_arn" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/outputs/HASH_SALT_SECRET_ARN"]
  value = module.hash_salts_secret.secret_arn

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}

module "run_dbt_tests" {
  source = "../modules/export"
  names  = ["/environment/${var.environment_name}/outputs/RUN_DBT_TESTS"]
  value = var.run_dbt_tests

  tags = {
    application = "hydra-telemetry-aws-ingest"
  }
}
