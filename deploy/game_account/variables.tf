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

variable "athena_result_prefix" {
  description = "Prefix for Athena results objects"
  default = "athena-results"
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

variable "analytics_account_id" {
  description = "Account ID of analytics account"
  default = "699244842232"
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

variable "ingest_api_stage_name" {
  description = "API Gateway stage name, must remain the same as api_stage_name at environment level"
  default = "prod"
}

variable "ingest_api_dns_switch_info" {
  description = "Info for DNS switch of ingest API route53 record, like <subdomain-name>:<ingest-api-id>"
  default = ""
  type = string

  validation {
    condition     = length(var.ingest_api_dns_switch_info) == 0 || length(regexall("(?P<subdomain>[a-z\\d-]+):(?P<api_id>[a-z\\d]+)", var.ingest_api_dns_switch_info)) > 0
    error_message = "Please give dns switch info in the format <subdomain-name>:<ingest-api-id>"
  }
}

variable "validate_ingest_api_dns_switch_certificate" {
  description = "Whether to ACM certificate validation (should not be set to true until NS records have been updated in master account)"
  default     = false
  type        = bool
}

variable "lambda_insights_layer_arn" {
    description = "ARN of Lambda Insights layer"
    default = "arn:aws:lambda:us-east-1:580247275435:layer:LambdaInsightsExtension:21"
}

variable "lambda_appconfig_layer_arn" {
    description = "ARN of Lambda AppConfig layer"
    default = "arn:aws:lambda:us-east-1:027255383542:layer:AWS-AppConfig-Extension:110"
}

variable "operation_ou_id" {
  description = "ID of Operations OU"
  default = "ou-b7kz-0x1eogq0"
}

variable "telemetry_api_client_key" {
  description = "API key for telemetry API"
  default = ""
  type = string
}

variable "backup_region" {
  description = "Region that hosts backups"
  default = "us-west-2"
}

variable "api_gateway_role_name" {
  description = "Name of IAM role that API Gateway assumes to access resources in product accounts. Change at master account level to in case of update"
  default = "aws_api_gateway_account"
}

variable "concurrent_lambda_executions_quota" {
  description = "Quota for concurrent lambda executions"
  default = 1000
}

locals {
  dev_service_degradation_response_plan_arn = "arn:aws:ssm-incidents::${data.aws_caller_identity.current.account_id}:response-plan/dev-service-degradation-response-plan"
  prod_service_degradation_response_plan_arn = "arn:aws:ssm-incidents::${data.aws_caller_identity.current.account_id}:response-plan/prod-service-degradation-response-plan"

  hex_user_arn = "arn:aws:iam::${var.analytics_account_id}:user/HexUser"
  analytics_qs_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/service-role/aws-quicksight-service-role-v0"
  analytics_sso_admin_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSAdministratorAccess_4c11a3897e121a37"
  analytics_power_user_role_arn = "arn:aws:iam::${var.analytics_account_id}:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AWSPowerUserAccess_a090743f984f55cf"

  curr_acct_id = data.aws_caller_identity.current.account_id
}

variable "adhoc_vpcs" {
  default = []
  type = list(string)
  description = "List of VPCs that are not managed by Terraform. Must be given as game_env apply --var adhoc_vpcs '[\"<vpc-name>#<vpc-id>\"]'"
}

variable "response_plan_type" {
  description = "internal, phoenix_facing or client_facing"
  type = string
  validation {
    condition     = contains(["internal", "phoenix_facing", "client_facing"], var.response_plan_type)
    error_message = "response_plan_type must be internal, phoenix_facing or client_facing."
  }
}

variable "waf_blocked_requests_anomaly_detection_band_width" {
  description = "Width of anomaly detection band for WAF blocked requests alarm"
  type = number
  default = 30
}
