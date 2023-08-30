variable "environment_alias_region" {
  description = "Region where environment alias is deployed"
}

variable "environment_alias_name" {
  description = "Name of the environment alias"
}

variable "environment_name" {
  description = "Name of environment, same as TF workspace"
}

# TODO rename this into TF state region
variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "game_account_remote_state_bucket" {
  description = "S3 bucket where game account remote state is stored"
}

variable "subdomain_name" {
  description = "Subdomain name to map to the API Gateway, like <subdomain-name>:<environment-name>"
  default = ""
}

variable "master_account_hosted_zone_name" {
  description = "Hosted zone name of master account. We do not read that value from master account TF state because we do not want member/game accounts to have access to master account"
  default = "telemetry.phxservices.net"
}

variable "validate_acm_certificate" {
  description = "Whether to ACM certificate validation (should not be set to true until NS records have been updated in master account)"
  default     = false
  type        = bool
}

variable "account_type" {
  description = "Type of account, e.g. dev, prod"
  type = string
  validation {
    condition     = contains(["dev", "prod"], var.account_type)
    error_message = "Account type must be one of dev or prod."
  }
}

variable "product_name" {
  description = "Name of product (can be a game, but also a service or other)"
}
