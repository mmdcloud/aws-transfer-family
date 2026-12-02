variable "name_prefix" {
  description = "Prefix used for naming workflow IAM roles and tags"
  type        = string
  default     = "sftp"
}

variable "source_bucket_id" {
  description = "Name/ID of the source S3 bucket where SFTP files land"
  type        = string
}

variable "source_bucket_arn" {
  description = "ARN of the source S3 bucket"
  type        = string
}

variable "enable_archive_copy" {
  description = "Whether the on-upload workflow copies ingested files into an archive/processed prefix"
  type        = bool
  default     = true
}

variable "archive_bucket_id" {
  description = "Optional separate S3 bucket ID for archived files (defaults to source_bucket_id)"
  type        = string
  default     = null
}

variable "archive_bucket_arn" {
  description = "Optional separate S3 bucket ARN for archived files (defaults to source_bucket_arn)"
  type        = string
  default     = null
}

variable "archive_prefix" {
  description = "Destination S3 key prefix (trailing slash preserves filename) for copied files"
  type        = string
  default     = "processed/"
}

variable "custom_lambda_arn" {
  description = "Optional AWS Lambda ARN for custom validation, malware scanning, or ETL step"
  type        = string
  default     = null
}

variable "custom_step_timeout_seconds" {
  description = "Timeout in seconds for the custom Lambda workflow step"
  type        = number
  default     = 60
}

variable "kms_key_arn" {
  description = "Optional KMS Key ARN if S3 bucket uses CMK encryption"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to workflow resources"
  type        = map(string)
  default     = {}
}
