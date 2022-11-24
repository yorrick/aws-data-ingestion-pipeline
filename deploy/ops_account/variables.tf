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

locals {
  # master account resources are all located in us-east-1
  master_account_secret_arn = "arn:aws:secretsmanager:us-east-1:${var.master_account_id}:secret:product_accounts"
  master_account_products_prod_ou_arn = "arn:aws:organizations::${var.master_account_id}:ou/o-e6gyh3whgr/ou-b7kz-l3c763xq"
  master_account_products_dev_ou_arn = "arn:aws:organizations::${var.master_account_id}:ou/o-e6gyh3whgr/ou-b7kz-u49fzkxb"
}

variable "ops_account_id" {
  default = "899095441857"
}

locals {
  incident_manager_escalation_plan_arn = "arn:aws:ssm-contacts:us-east-1:${var.ops_account_id}:contact/default-escalation-plan"
  dev_incident_manager_data-loss_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-data-loss-response-plan"
  prod_incident_manager_data-loss_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/prod-data-loss-response-plan"
  incident_manager_dev-integration-broken_response_plan_arn = "arn:aws:ssm-incidents::${var.ops_account_id}:response-plan/dev-integration-broken-response-plan"
}
