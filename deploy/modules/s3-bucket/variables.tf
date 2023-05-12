variable "bucket_name" {
  description = "Name of the S3 bucket to create"
  type = string
}

variable "backups_enabled" {
  description = "Enable backups for the S3 bucket (replication to another region)"
  type = bool
  default = false
}

variable "backup_bucket_name" {
  description = "Name of the S3 bucket to create, if backups are enabled"
  type = string
  default = ""
}

variable "bucket_policy" {
  description = "Policy to apply to the S3 bucket"
  type = string
  default = ""
}
