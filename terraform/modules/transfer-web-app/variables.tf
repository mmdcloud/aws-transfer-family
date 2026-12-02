variable "web_app_name" {
  description = "Logical name prefix for the Transfer Family Web App and supporting IAM/S3 Access Grants resources"
  type        = string
  default     = "sftp-web-app"
}

variable "bucket_id" {
  description = "S3 bucket ID/name exposed through the Transfer Family Web App"
  type        = string
}

variable "bucket_arn" {
  description = "S3 bucket ARN exposed through the Transfer Family Web App"
  type        = string
}

variable "identity_center_instance_arn" {
  description = "ARN of the AWS IAM Identity Center instance. If null, the module attempts auto-discovery in the current region."
  type        = string
  default     = null
}

variable "endpoint_policy" {
  description = "Endpoint policy for the web app: STANDARD or FIPS"
  type        = string
  default     = "STANDARD"

  validation {
    condition     = contains(["STANDARD", "FIPS"], var.endpoint_policy)
    error_message = "endpoint_policy must be STANDARD or FIPS."
  }
}

variable "provisioned_units" {
  description = "Number of provisioned web app units for concurrent browser sessions"
  type        = number
  default     = 1
}

variable "enable_vpc_endpoint" {
  description = "Whether to host the web app endpoint inside a dual-stack VPC"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID (must support dual-stack IPv4/IPv6 when enable_vpc_endpoint is true)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "List of VPC subnet IDs for the web app endpoint"
  type        = list(string)
  default     = []
}

variable "vpc_security_group_ids" {
  description = "Optional existing Security Group IDs for the web app VPC endpoint"
  type        = list(string)
  default     = []
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks permitted to access HTTPS port 443 on the web app when managed SG is created"
  type        = list(string)
  default     = []
}

variable "manage_s3_access_grants" {
  description = "Whether to provision S3 Access Grants location and grants for the web app"
  type        = bool
  default     = true
}

variable "create_access_grants_instance" {
  description = "Whether to create the regional S3 Access Grants instance (set false if one already exists in this account/region)"
  type        = bool
  default     = true
}

variable "access_grants" {
  description = "Map of S3 Access Grants assigning IAM Identity Center users/groups or IAM principals to bucket sub-prefixes"
  type = map(object({
    grantee_type       = string # DIRECTORY_USER, DIRECTORY_GROUP, or IAM
    grantee_identifier = string # Identity Center GUID or IAM ARN
    permission         = string # READ, WRITE, or READWRITE
    s3_sub_prefix      = optional(string, null)
  }))
  default = {}
}

variable "configure_bucket_cors" {
  description = "Whether to configure S3 bucket CORS allowing browser uploads/downloads strictly from the Web App origin"
  type        = bool
  default     = true
}

variable "enable_customization" {
  description = "Whether to customize the Web App portal title/logo/favicon"
  type        = bool
  default     = true
}

variable "portal_title" {
  description = "Browser title displayed on the Transfer Family Web App portal"
  type        = string
  default     = "Enterprise Secure File Transfer Portal"
}

variable "logo_file_base64" {
  description = "Optional Base64-encoded logo image for the Web App portal"
  type        = string
  default     = null
}

variable "favicon_file_base64" {
  description = "Optional Base64-encoded favicon image for the Web App portal"
  type        = string
  default     = null
}

variable "kms_key_arn" {
  description = "Optional KMS Key ARN if S3 bucket uses CMK encryption"
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to Web App resources"
  type        = map(string)
  default     = {}
}
