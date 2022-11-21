variable "secret_name" {
  description = "Name of secret"
  type        = string
}

variable "kms_key_id" {
  description = "ARN of KMS key to use for encryption"
  type = string
}

variable "ops_role_arn" {
  description = "ARN of role used by operation account"
  type = string
}

variable "github_actions_role_arn" {
  description = "ARN of role used by Github actions"
  default = ""
  type = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type = map(string)
}
