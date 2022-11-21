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
