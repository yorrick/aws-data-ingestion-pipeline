variable "output_prefix" {
  type = string
  description = "Output prefix on S3 bucket"
  default = "events-partitioned"
}

variable "pipeline_region" {
  description = "Region where pipeline is deployed"
}

# TODO rename this into TF state region
variable "terraform_backend_region" {
  description = "Region that hosts Terraform state files"
}

variable "game_account_remote_state_bucket" {
}

variable "log_level" {
  default = "WARNING"
}

variable "lambda_reserved_concurrent_executions" {
  default = -1
}
