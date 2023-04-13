variable "names" {
  default     = []
  description = "List of SSM parameter names"
  type        = list(string)
}

variable "value" {
  description = "The value of the parameter"
  type        = string
}

variable "tags" {
  default     = {}
  description = "A map of tags to add to module resources"
  type        = map(string)
}

variable "type" {
  description = "The type of parameter. Valid values: String, StringList, SecureString"
  default     = "SecureString"
  type        = string
}
