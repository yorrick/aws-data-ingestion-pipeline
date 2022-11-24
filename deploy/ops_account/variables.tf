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

# master account resources are all located in us-east-1
variable "master_account_secret_arn" {
  default = "arn:aws:secretsmanager:us-east-1:529428812854:secret:product_accounts"
}

variable "master_account_products_prod_ou_arn" {
  default = "arn:aws:organizations::529428812854:ou/o-e6gyh3whgr/ou-b7kz-l3c763xq"
}

variable "master_account_products_dev_ou_arn" {
  default = "arn:aws:organizations::529428812854:ou/o-e6gyh3whgr/ou-b7kz-u49fzkxb"
}

variable "incident_manager_escalation_plan_arn" {
  default = "arn:aws:ssm-contacts:us-east-1:899095441857:contact/default-escalation-plan"
}

variable "incident_manager_data-loss_response_plan_arn" {
  default = "arn:aws:ssm-incidents::899095441857:response-plan/data-loss-response-plan"
}

variable "incident_manager_dev-integration-broken_response_plan_arn" {
  default = "arn:aws:ssm-incidents::899095441857:response-plan/dev-integration-broken-response-plan"
}
