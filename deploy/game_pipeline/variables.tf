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

variable "pipeline_name" {
  description = "Name of pipeline, same as TF workspace"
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

variable "dynamodb_model_store" {
  default = true
}

variable "models_client_caching_ttl_in_seconds" {
  default = 60
}

variable "allow_timestamp_and_event_id_override" {
  default = false
  description = "Whether we allow clients to force values for timestamp and event_id"
}

variable "lambda_reserved_concurrent_executions" {
  default = -1
}

variable "gb_scanned_cutoff_per_query" {
  default = 1
}

variable "firehose_buffer_size_in_mb" {
  default = 64
}

variable "firehose_buffer_size_in_seconds" {
  default = 60
}

variable "firehose_partitioning_retry_duration" {
  default = 300
}

variable "data_compression_format" {
  default = "GZIP"
}

variable "api_stage_name" {
  description = "API Gateway stage name. Also used to configure FastAPI (https://fastapi.tiangolo.com/advanced/behind-a-proxy/)"
  default = "prod"
}

variable "phx_vpn_cidrs" {
  default = {
    "BBY office" = "135.84.178.32/28"
    "VAN DC" = "23.161.176.0/24"
    "MTL office" = "50.21.172.160/29"
  }
}

variable "extra_whitelisted_ips" {
  default = {
    "yorrick" = "96.43.229.104/32"
  }
}

variable "default_monitoring_period_in_seconds" {
  description = "Default monitoring period for Cloudwatch alarms, in seconds"
  default = 300
}

variable "hydra_prototyping_account_number" {
  default = "491730580082"
}

# https://cloud.google.com/storage-transfer/docs/reference/rest/v1/googleServiceAccounts/get?apix_params=%7B%22projectId%22%3A%22491730580082%22%7D
variable "hydra_prototyping_subject_id" {
  default = "117025908116781636483"
}

# get this value from BQ external connections
variable "big_query_google_identity" {
  default = "110238886372243053935"
}
