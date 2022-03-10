variable "resource_prefix" {
  type = string
  description = "Prefix used for resources, allow to deploy multiple versions of telemetry poc to the same AWS account"

  validation {
    condition     = length(var.resource_prefix) > 1
    error_message = "Resource prefix cannot be empty."
  }
}

variable "output_prefix" {
  type = string
  description = "Output prefix on S3 bucket"
  default = "events-partitioned"
}
