variable "account_name" {
  description = "Logical name of account, such as insights-dev"
  default = "phxlabs"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}
