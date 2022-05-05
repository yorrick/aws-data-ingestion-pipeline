variable "availability_zones" {
  description = "Name of availability zones to use. For High Availability, use at least 2."
  default = ["a"]
}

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

variable "models_client_caching_ttl_in_seconds" {
  default = 60
}

variable "lambda_reserved_concurrent_executions" {
  default = -1
}

variable "firehose_buffer_size_in_mb" {
  default = 64
}

variable "firehose_buffer_size_in_seconds" {
  default = 60
}
