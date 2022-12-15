variable "bucket_prefix" {
  description = "Prefix used in name of bucket"
}

variable "kms_key_arn" {
  description = "ARN of KMS key used to encrypt bucket. Default AWS managed key is used if not specified"
  nullable    = true
  default     = null
}
