variable "ecs_task_iam_policies" {
  type = list(string)
  description = "ARNs of policies to associate to ECS task role"
}

variable "kms_key_arn" {
  description = "ARN of KMS key to use for logs"
}

variable "subnets" {
  description = "Ids of subnets to use to run DBT into"
  type = list(string)
}

variable "vpc_id" {
  description = "Id of VPC to use to run DBT into"
  type = string
}

variable "dbt_select" {
  description = "Selected models that DBT will run"
}

variable "dbt_exports_enabled" {
  description = "Whether to enable external integration DBT exports"
}

variable "run_dbt_tests" {
  description = "Whether to run DBT tests"
}

variable "schedule_expression" {
  description = "Cron or rate expression for DBT (PST timezone)"
}

variable "image" {
  description = "Docker image to run"
}

variable "account_name" {
  description = "Name of account, used to get the name of packaged app on S3"
  type = string
}

variable "environment_name" {
  description = "Name of environment, used to get the name of packaged app on S3"
  type = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type = map(string)
}
