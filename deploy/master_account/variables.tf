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

variable "athena_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "athena"
}

variable "sqlworkbench_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "sqlworkbench"
}

variable "ops_account_id" {
  description = "Account ID of ops account"
  default = "899095441857"
}

locals {
  ops_role_arn = "arn:aws:iam::${var.ops_account_id}:role/app_versions_cloudwatch_widget"
}

variable "cost_and_usage_reports_bucket" {
    description = "S3 bucket where cost and usage reports are stored"
    default = "phxlabs-cost-usage-reports-us-east-1"
}

variable "cost_explorer_enabled_tags" {
  default = [
    "product_name",
    "account_type",
    "application",
    "environment",
  ]
}

variable "allowed_tag_keys" {
  default = [
    "managed_by",
    "Name",
    "access-pii",
    "protects-pii",
    "waf_telemetry_api_protection",
  ]
}
