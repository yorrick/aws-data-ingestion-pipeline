variable "output_prefix" {
  type = string
  description = "Output prefix on S3 bucket"
  default = "events-partitioned"
}

variable "region" {
}

variable "log_level" {
  default = "WARNING"
}

variable "lambda_reserved_concurrent_executions" {
  default = 50
}

#variable "lambda_provisioned_concurrent_executions" {
#  default = 1
#}
