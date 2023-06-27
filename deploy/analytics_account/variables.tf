variable "account_name" {
  description = "Logical name of account, such as insights-dev"
  default = "analytics"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "log_level" {
  default = "INFO"
}
