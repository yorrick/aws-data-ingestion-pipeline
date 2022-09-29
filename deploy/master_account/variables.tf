variable "account_name" {
  description = "Logical name of account, such as insights-dev"
  default = "phxlabs"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "master_account_hosted_zone_name" {
  description = "Hosted zone name of master account. We do not read that value from master account TF state because we do not want member/game accounts to have access to master account"
  default = "telemetry.phxservices.net"
}
