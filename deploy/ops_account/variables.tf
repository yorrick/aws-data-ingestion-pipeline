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


locals {
  # product accounts list of environments is located in us-east-1
  product_accounts_environments_secret_arn = "arn:aws:secretsmanager:${data.aws_region.main.name}:*:secret:/environments"

  default_escalation_plan = "arn:aws:ssm-contacts:${data.aws_region.main.name}:${data.aws_caller_identity.current.account_id}:contact/default-escalation-plan"
}

variable "athena_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "athena"
}

variable "sqlworkbench_policy_name" {
  # do not change this value without updating the matching variable in game_account resources
  default = "sqlworkbench"
}

variable "phx_vpn_cidrs" {
  default = {
    # remove this after Saturday, July 15th
    "BBY office legacy" = "135.84.178.32/28"
    "BBY office" = "23.161.176.0/24"
    "VAN DC" = "23.161.176.0/24"
    "MTL office" = "50.21.172.160/29"
  }
  type = map(string)
}

variable "root_ou_id" {
  description = "Root OU ID"
  # Can't use data.aws_organizations_organization.current.roots[0].id because of
  # https://github.com/hashicorp/terraform-provider-aws/issues/18590
  default = "r-b7kz"
}

variable "extra_whitelisted_ips" {
  default = []
  type = list(string)
  description = "Extra whitelisted IPs for API Gateway, Redshift and so on. Must be given as ./deploy/game_environment.py apply --var extra_whitelisted_ips '[\"<ip-label-for-tracability>#11.22.33.44\"]'"
}

variable "backup_region" {
  description = "Region that hosts backups"
  # us-west-2 is supported by Control Tower, while us-east-1 is not
  default = "us-west-2"
}

variable "slack_channels" {
  default = {
    liveops_production_alerts = {
      channel_id   = "C03EH1ZTBAS"
      workspace_id = "T02H74TGF"
    }

    liveops_test_alerts = {
      channel_id   = "C03G4JFPHSQ"
      workspace_id = "T02H74TGF"
    }

    liveops_security_alerts = {
      channel_id   = "C055G6ANZ42"
      workspace_id = "T02H74TGF"
    }
  }
}

variable "default_vpc_id" {
  description = "Default VPC ID"
  default = "vpc-0bcc1de3ddd8588b2"
}

variable "enable_audit_manager" {
  description = "Whether to setup Audit Manager"
  default = false
}

variable "analysts_slack_group_id" {
  description = "Slack group ID for analysts"
}
