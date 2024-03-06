
variable "google_aud" {
  description = "Google Audience Value for AssumeRoleWithWebIdentity"
  type        = string
}

variable "read_s3_bucket_arn" {
  description = "Target bucket that GCP will be able to read.  Usually telemetry."
  type        = string
}
