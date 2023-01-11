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
