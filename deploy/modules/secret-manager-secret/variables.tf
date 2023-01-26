variable "secret_name" {
  description = "Name of secret"
  type        = string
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

variable "write_roles" {
  description = "ARN of roles that are allowed writes"
  default = []
  type = list(string)
}

variable "tags" {
  description = "Tags to apply to resources"
  type = map(string)
}
