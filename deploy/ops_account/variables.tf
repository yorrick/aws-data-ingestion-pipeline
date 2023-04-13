variable "account_name" {
  description = "Logical name of account, such as insights-dev"
  default = "ops"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "log_level" {
  default = "INFO"
}

variable "product_accounts_terraform_info_secret_arn" {
  default = "arn:aws:secretsmanager:*:*:secret:/environment/*/TERRAFORM_INFO"
}

variable "product_accounts_ingest_app_info_secret_arn" {
  default = "arn:aws:secretsmanager:*:*:secret:/environment/*/INGEST_APP_INFO"
}

variable "product_accounts_processing_app_info_secret_arn" {
  default = "arn:aws:secretsmanager:*:*:secret:/environment/*/PROCESSING_APP_INFO"
}

# product accounts list of environments is located in us-east-1
variable "product_accounts_environments_secret_arn" {
  default = "arn:aws:secretsmanager:us-east-1:*:secret:/environments"
}



variable "master_account_id" {
  default = "529428812854"
}

variable "org_id" {
  default = "o-e6gyh3whgr"
}

locals {
  # master account resources are all located in us-east-1
  master_account_secret_arn = "arn:aws:secretsmanager:us-east-1:${var.master_account_id}:secret:product_accounts"
  master_account_products_prod_ou_arn = "arn:aws:organizations::${var.master_account_id}:ou/${var.org_id}/ou-b7kz-l3c763xq"
  master_account_products_dev_ou_arn = "arn:aws:organizations::${var.master_account_id}:ou/${var.org_id}/ou-b7kz-u49fzkxb"
}

variable "athena_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "athena"
}

variable "sqlworkbench_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "sqlworkbench"
}

variable "ops_account_id" {
  default = "899095441857"
}

variable "phx_vpn_cidrs" {
  default = {
    "BBY office" = "135.84.178.32/28"
    "VAN DC" = "23.161.176.0/24"
    "MTL office" = "50.21.172.160/29"
  }
}

variable "root_ou_id" {
  description = "Root OU ID"
  # Can't use data.aws_organizations_organization.current.roots[0].id because of
  # https://github.com/hashicorp/terraform-provider-aws/issues/18590
  default = "r-b7kz"
}

variable "extra_whitelisted_ips" {
  default = []
  type = list(string)
  description = "Extra whitelisted IPs for API Gateway, Redshift and so on. Must be given as ./deploy/game_environment.py apply --var extra_whitelisted_ips '[\"<ip-label-for-tracability>#11.22.33.44\"]'"
}

locals {
  incident_manager_escalation_plan_arn = "arn:aws:ssm-contacts:us-east-1:${var.ops_account_id}:contact/default-escalation-plan"

  dev_data_loss_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-data-loss-response-plan"
  prod_data_loss_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-data-loss-response-plan"

  dev_service_degradation_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-service-degradation-response-plan"
  prod_service_degradation_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-service-degradation-response-plan"

  dev_data_not_ready_for_processing_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-data-not-ready-for-processing-response-plan"
  prod_data_not_ready_for_processing_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-data-not-ready-for-processing-response-plan"

  dev_data_processing_failed_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-data-processing-failed-response-plan"
  prod_data_processing_failed_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-data-processing-failed-response-plan"

  prod_data_processing_dbt_query_execution_time_anomaly_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-data-processing-dbt-query-execution-time-anomaly-response-plan"

  internal_ops_monitoring_failure_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/internal-ops-monitoring-failure-response-plan"
}

variable "backup_region" {
  description = "Region that hosts backups"
  # us-west-2 is supported by Control Tower, while us-east-1 is not
  default = "us-west-2"
}
