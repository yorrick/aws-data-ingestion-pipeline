variable "secret_name" {
  description = "Name of secret"
  type        = string
}

variable "replica_region" {
  description = "Region to replicate to"
  type        = string
  default     = null
}

variable "kms_key_id" {
  description = "ARN of KMS key to use for encryption"
  type = string
}

variable "read_roles" {
  description = "ARN of roles that are allowed reads"
  default = []
  type = list(string)
}

variable "read_ou_paths" {
  description = "OU paths that are allowed reads"
  default = []
  type = list(string)
}

variable "write_roles" {
  description = "ARN of roles that are allowed writes"
  default = []
  type = list(string)
}

variable "tags" {
  description = "Tags to apply to resources"
  type = map(string)
}

variable "secret_string_init" {
  description = "string to init our secret with"
  default = "{}"
  type = string
}

variable "update_when_secret_changes" {
  description = "should changing the secret impact the lifecycle of the resource"
  default = false
  type = bool
}