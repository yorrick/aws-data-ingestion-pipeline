
variable "logging_bucket_name" {
  description = "The name of the bucket to store the logs in"
  type = string
}

variable "logs_prefix" {
  description = "The prefix to use for the logs"
  type = string
  default = "logs"
}
