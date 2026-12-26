variable "region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

variable "sftp_user_name" {
  description = "Username for the SFTP user"
  type        = string
}

variable "create_ssh_key" {
  description = "Whether to register an SSH public key for the SFTP user"
  type        = bool
  default     = true
}

variable "ssh_public_key" {
  description = "Client-provided SSH public key (OpenSSH format). If provided, tls_private_key is bypassed for security."
  type        = string
  default     = null
}

variable "enable_vpc_endpoint" {
  description = "Whether to deploy the SFTP server inside a VPC for restricted network access"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID where the SFTP endpoint will be created (required if enable_vpc_endpoint is true)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "List of VPC Subnet IDs for the SFTP endpoint"
  type        = list(string)
  default     = []
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks permitted to connect to SFTP over port 22 when VPC endpoint is enabled"
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 90
}

# -----------------------------------------------------------------------------------------
# CloudWatch Alarms & SNS Alerting Configuration
# -----------------------------------------------------------------------------------------
variable "alert_email" {
  description = "Optional email address to subscribe to the SFTP alerts SNS topic (requires confirmation)"
  type        = string
  default     = null
}

variable "alarm_sns_topic_arns" {
  description = "Additional existing SNS topic ARNs to notify on CloudWatch alarms (e.g., Slack/PagerDuty)"
  type        = list(string)
  default     = []
}

variable "alarm_auth_failure_threshold" {
  description = "Failed authentication attempts in 5 minutes before triggering alarm"
  type        = number
  default     = 5
}

variable "alarm_transfer_error_threshold" {
  description = "SFTP transfer errors in 5 minutes before triggering alarm"
  type        = number
  default     = 3
}

variable "alarm_partial_upload_threshold" {
  description = "Interrupted/partial uploads in 5 minutes before triggering alarm"
  type        = number
  default     = 3
}

variable "alarm_high_egress_bytes_threshold" {
  description = "Bytes downloaded (BytesOut) in 5 minutes before triggering data exfiltration/spike alarm (default 1 GB)"
  type        = number
  default     = 1073741824
}

variable "alarm_high_ingress_bytes_threshold" {
  description = "Bytes uploaded (BytesIn) in 5 minutes before triggering high ingress alarm (default 5 GB)"
  type        = number
  default     = 5368709120
}

variable "enable_inactivity_alarm" {
  description = "Alert if zero files are uploaded over a 24-hour window (useful for SLA-bound partner feeds)"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------------------
# Managed Workflow Configuration
# -----------------------------------------------------------------------------------------
variable "enable_workflow" {
  description = "Enable AWS Transfer Family managed workflows for on_upload and on_partial_upload processing"
  type        = bool
  default     = true
}

variable "enable_workflow_archive_copy" {
  description = "Copy successfully uploaded files to an archive/processed prefix via the on_upload workflow"
  type        = bool
  default     = true
}

variable "workflow_archive_prefix" {
  description = "Destination S3 prefix (with trailing slash) for workflow-archived files"
  type        = string
  default     = "processed/"
}

variable "workflow_custom_lambda_arn" {
  description = "Optional AWS Lambda ARN for custom file validation / malware scanning inside the workflow"
  type        = string
  default     = null
}

# -----------------------------------------------------------------------------------------
# Outbound SFTP Connector Configuration
# -----------------------------------------------------------------------------------------
variable "enable_sftp_connector" {
  description = "Enable AWS Transfer Family outbound SFTP Connector for automated partner file transfers"
  type        = bool
  default     = false
}

variable "connector_name" {
  description = "Logical name for the SFTP connector"
  type        = string
  default     = "sftp-outbound-connector"
}

variable "connector_url" {
  description = "Remote partner SFTP server URL (e.g., sftp://sftp.partner.com)"
  type        = string
  default     = null
}

variable "connector_trusted_host_keys" {
  description = "List of trusted SSH host public keys for the remote partner SFTP server"
  type        = list(string)
  default     = []
}

variable "connector_security_policy_name" {
  description = "Security policy for the SFTP connector"
  type        = string
  default     = "TransferSFTPConnectorSecurityPolicy-2024-03"
}

variable "connector_user_secret_id" {
  description = "Existing AWS Secrets Manager secret ARN/ID for connector credentials (if null, a new secret is created)"
  type        = string
  default     = null
}

variable "connector_username" {
  description = "Remote SFTP username (used when provisioning a new connector secret)"
  type        = string
  default     = null
  sensitive   = true
}

variable "connector_private_key" {
  description = "Remote SFTP SSH private key (used when provisioning a new connector secret)"
  type        = string
  default     = null
  sensitive   = true
}

variable "connector_password" {
  description = "Optional remote SFTP password (used when provisioning a new connector secret)"
  type        = string
  default     = null
  sensitive   = true
}

variable "connector_vpc_lattice_resource_configuration_arn" {
  description = "Optional VPC Lattice Resource Configuration ARN for private outbound SFTP connectivity"
  type        = string
  default     = null
}

# -----------------------------------------------------------------------------------------
# Transfer Family Web App Configuration (Browser Portal + IAM Identity Center + S3 Access Grants)
# -----------------------------------------------------------------------------------------
variable "enable_web_app" {
  description = "Enable AWS Transfer Family Web App browser portal integrated with IAM Identity Center and S3 Access Grants"
  type        = bool
  default     = false
}

variable "web_app_name" {
  description = "Logical name prefix for the Transfer Family Web App"
  type        = string
  default     = "sftp-web-app"
}

variable "web_app_identity_center_instance_arn" {
  description = "IAM Identity Center instance ARN (auto-discovered in region if null)"
  type        = string
  default     = null
}

variable "web_app_endpoint_policy" {
  description = "Web App endpoint cryptographic policy: STANDARD or FIPS"
  type        = string
  default     = "STANDARD"
}

variable "web_app_provisioned_units" {
  description = "Number of provisioned concurrent units for the Web App"
  type        = number
  default     = 1
}

variable "web_app_enable_vpc_endpoint" {
  description = "Host the Web App inside a dual-stack VPC instead of a public endpoint"
  type        = bool
  default     = false
}

variable "web_app_vpc_id" {
  description = "Dual-stack VPC ID for hosting the Web App endpoint"
  type        = string
  default     = null
}

variable "web_app_subnet_ids" {
  description = "Subnet IDs for hosting the Web App VPC endpoint"
  type        = list(string)
  default     = []
}

variable "web_app_allowed_cidr_blocks" {
  description = "CIDR blocks allowed to reach the Web App HTTPS endpoint (port 443) when VPC-hosted"
  type        = list(string)
  default     = []
}

variable "web_app_create_access_grants_instance" {
  description = "Create a regional S3 Access Grants instance (set false if one already exists in this account/region)"
  type        = bool
  default     = true
}

variable "web_app_access_grants" {
  description = "Map of S3 Access Grants mapping Identity Center users/groups or IAM principals to S3 prefixes"
  type = map(object({
    grantee_type       = string
    grantee_identifier = string
    permission         = string
    s3_sub_prefix      = optional(string, null)
  }))
  default = {}
}

variable "web_app_portal_title" {
  description = "Custom browser title for the Transfer Family Web App portal"
  type        = string
  default     = "Enterprise Secure File Transfer Portal"
}