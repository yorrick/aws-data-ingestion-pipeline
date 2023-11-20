variable "event_pattern" {
  description = "The event pattern to match for the rule"
  type = string
}

variable "resources_name" {
  description = "The name of the resources to be created"
  type = string
}

variable "kms_key_arn" {
  description = "The KMS key ARN to use for encryption"
  type = string
}

variable "failure_log_filter_pattern" {
  description = "The filter pattern to use to identify failed events"
  type = string
  default = ""
}

variable "metric_namespace" {
  description = "The namespace to use for the metrics"
  type = string
  default = ""
}

variable "metric_value" {
  description = "The namespace to use for the metrics"
  type = string
  default = "1"
}

variable "metric_name" {
  description = "The name of the metric to use for the metrics"
  type = string
  default = ""
}

variable "dimensions" {
  description = "The dimensions to use for the metrics"
  type = map(string)
  default = {}
}

variable "tags" {
  description = "The tags to apply to the resources"
  type = map(string)
  default = {}
}
