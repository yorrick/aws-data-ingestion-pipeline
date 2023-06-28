






variable "cloudformation_stack_set_name" {
  description = "Name of the stack set"
  type        = string
}

variable "cloudformation_stack_set_description" {
  description = "Description of the stack set"
  type        = string
  default     = "Stack set created by Terraform"
}

variable "cloudformation_template_body" {
  description = "Template body for the stack"
  type        = string
}

variable "parameters" {
  description = "Parameters for the stack"
  type        = any
  default     = {}
}

variable "deploy_to_management_account" {
  description = "Whether to deploy to management account"
  type        = bool
  default     = false
}

variable "organizational_unit_ids" {
  description = "List of organizational unit IDs to deploy to"
  type        = list(string)
  default     = []
}

variable "target_regions" {
  description = "List of regions to deploy to"
  type        = list(string)
  default     = []
}

variable "capabilities" {
  description = "List of capabilities required to deploy the stack"
  type        = list(string)
  default     = []
}

