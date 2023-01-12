variable "account_name" {
  description = "Logical name of account, such as insights-dev"
}

variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "supported_environment_regions" {
  description = "Regions where environments can be deployed (where artifacts - lambda layers and lambda code - are published)"
  type = set(string)
  default = [
#    "ca-central-1",
    "us-east-1"
  ]
}

variable "athena_policy_name" {
  # do not change this value without updating the matching variable in master_account resources
  default = "athena"
}

variable "sqlworkbench_policy_name" {
  # do not change this value without updating the matching variable in master_account resources
  default = "sqlworkbench"
}
variable "ops_account_id" {
  description = "Account ID of ops account"
  default = "899095441857"
}

variable "artifacts_bucket_prefix" {
  description = "Prefix for artifacts bucket in Ops account"
  default = "phxlabs-ops-telemetry-artifacts"
}

locals {
  ops_role_arn = "arn:aws:iam::${var.ops_account_id}:role/app_versions_cloudwatch_widget"
}

variable "product_name" {
  description = "Name of product (can be a game, but also a service or other)"
}

variable "account_type" {
  description = "Type of account, e.g. dev, prod"
  type = string
  validation {
    condition     = contains(["dev", "prod"], var.account_type)
    error_message = "Account type must be one of dev or prod."
  }
}

variable "master_account_hosted_zone_name" {
  description = "Hosted zone name of master account. We do not read that value from master account TF state because we do not want member/game accounts to have access to master account"
  default = "telemetry.phxservices.net"
}

variable "support_dns_switch_for_multiple_environments" {
  description = "Whether to create a hosted zone at game account level to support DNS switch between multiple environments"
  default = false
  type = bool
}

variable "validate_acm_certificate" {
  description = "Whether to ACM certificate validation (should not be set to true until NS records have been updated in master account)"
  default     = false
  type        = bool
}

variable "ingest_api_id" {
  description = "Ingest API id at environment level that we want to point to"
  default = ""
  type = string
}

variable "ingest_api_stage_name" {
  description = "API Gateway stage name, must remain the same as api_stage_name at environment level"
  default = "prod"
}
