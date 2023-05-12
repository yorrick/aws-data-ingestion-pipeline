variable "topic_name" {
  description = "Name of SNS topic"
  type        = string
}

variable "topic_policy" {
  description = "Policy for SNS topic"
  type        = string
  default     = ""
}