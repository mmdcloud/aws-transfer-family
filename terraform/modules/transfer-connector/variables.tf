variable "connector_name" {
  description = "Logical name for the SFTP connector and its supporting IAM/logging resources"
  type        = string
  default     = "sftp-outbound-connector"
}

variable "url" {
  description = "Remote partner SFTP endpoint URL (e.g., sftp://sftp.partner.com). Leave null if using VPC Lattice egress."
  type        = string
  default     = null
}

variable "trusted_host_keys" {
  description = "List of trusted SSH public host keys for verifying the remote SFTP server identity"
  type        = list(string)
}

variable "security_policy_name" {
  description = "Cryptographic security policy for the SFTP connector (must start with TransferSFTPConnectorSecurityPolicy-)"
  type        = string
  default     = "TransferSFTPConnectorSecurityPolicy-2024-03"
}

variable "s3_bucket_arn" {
  description = "ARN of the S3 bucket used as source/destination for connector transfers"
  type        = string
}

variable "user_secret_id" {
  description = "Optional ARN/ID of an existing Secrets Manager secret. If null, a new secret is provisioned."
  type        = string
  default     = null
}

variable "connector_username" {
  description = "Username on the remote SFTP server (used when creating a new Secrets Manager secret)"
  type        = string
  default     = null
  sensitive   = true
}

variable "connector_private_key" {
  description = "SSH private key (PEM/OpenSSH) for authenticating to the remote SFTP server"
  type        = string
  default     = null
  sensitive   = true
}

variable "connector_password" {
  description = "Optional password for authenticating to the remote SFTP server"
  type        = string
  default     = null
  sensitive   = true
}

variable "secret_recovery_window_days" {
  description = "Recovery window in days before Secrets Manager secret permanent deletion"
  type        = number
  default     = 30
}

variable "vpc_lattice_resource_configuration_arn" {
  description = "Optional VPC Lattice Resource Configuration ARN for private outbound SFTP connectivity"
  type        = string
  default     = null
}

variable "vpc_lattice_port_number" {
  description = "Port number for VPC Lattice SFTP routing"
  type        = number
  default     = 22
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days for connector logs"
  type        = number
  default     = 90
}

variable "kms_key_arn" {
  description = "Optional KMS Key ARN for encrypting Secrets Manager secret, logs, and S3 objects"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to connector resources"
  type        = map(string)
  default     = {}
}
