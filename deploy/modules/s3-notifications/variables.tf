
variable "bucket" {
  type        = string
  description = "S3 bucket to trigger the notification"
}

variable "notification_prefix" {
  type        = string
  description = "Prefix for S3 notifications"
}

variable "s3_events_type" {
  type        = list(string)
  description = "Type of S3 events to trigger the notification"
  default = ["s3:ObjectCreated:*"]
}

variable "tags" {
  type        = map
  description = "Tags to apply to all resources"
  default = {}
}