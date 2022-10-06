variable "create_command" {
  description = "Script to create resources"
}

variable "destroy_command" {
  description = "Script to destroy resources"
}

variable "triggers" {
  description = "Set of properties that trigger adhoc resource re-creation"
  type        = map(string)
}

