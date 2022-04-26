variable "output_prefix" {
  type = string
  description = "Output prefix on S3 bucket"
  default = "events-partitioned"
}

variable "pipeline_region" {
  description = "Region where pipeline is deployed"
}

variable "main_region" {
  description = "Region that hosts Terraform state files"
}

variable "log_level" {
  default = "WARNING"
}

variable "lambda_reserved_concurrent_executions" {
  default = 50
}
