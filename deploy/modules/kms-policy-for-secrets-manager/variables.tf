
variable "actions" {
  description = "The actions to allow"
  type        = list(string)
}

variable "secret_arn" {
  description = "The ARN of the secret to allow access to"
  type        = string
}

variable "ou_path" {
  description = "The OU path to allow access to"
  type        = string
  default     = ""
}

variable "principals_identifiers" {
  type        = list(string)
  description = "Principal identifiers"
  default     = ["*"]
}

locals {
  region = split(":", var.secret_arn)[3]
}

