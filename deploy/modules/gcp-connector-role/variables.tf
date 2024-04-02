
variable "google_auds" {
  description = "Google Audience Values for AssumeRoleWithWebIdentity"
  type        = list(string)
}

variable "read_s3_bucket_arn" {
  description = "Target bucket that GCP will be able to read.  Usually telemetry."
  type        = string
}
