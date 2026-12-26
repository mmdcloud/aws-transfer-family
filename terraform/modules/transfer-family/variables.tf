# -----------------------------------------------------------------------------------------
# Transfer Server Variables
# -----------------------------------------------------------------------------------------
variable "server_name" {
  description = "Name tag for the Transfer Family server"
  type        = string
  default     = "sftp-server"
}

variable "identity_provider_type" {
  description = "The mode of authentication for the Transfer Family server"
  type        = string
  default     = "SERVICE_MANAGED"
  validation {
    condition     = contains(["SERVICE_MANAGED", "API_GATEWAY", "AWS_DIRECTORY_SERVICE", "AWS_LAMBDA"], var.identity_provider_type)
    error_message = "Identity provider type must be one of: SERVICE_MANAGED, API_GATEWAY, AWS_DIRECTORY_SERVICE, AWS_LAMBDA"
  }
}

variable "protocols" {
  description = "File transfer protocols to support"
  type        = list(string)
  default     = ["SFTP"]
  validation {
    condition     = alltrue([for p in var.protocols : contains(["SFTP", "FTP", "FTPS", "AS2"], p)])
    error_message = "Protocols must be one or more of: SFTP, FTP, FTPS, AS2"
  }
}

variable "endpoint_type" {
  description = "Type of endpoint for the Transfer Family server"
  type        = string
  default     = "PUBLIC"
  validation {
    condition     = contains(["PUBLIC", "VPC", "VPC_ENDPOINT"], var.endpoint_type)
    error_message = "Endpoint type must be one of: PUBLIC, VPC, VPC_ENDPOINT"
  }
}

variable "domain" {
  description = "The domain of the storage system (S3 or EFS)"
  type        = string
  default     = "S3"
  validation {
    condition     = contains(["S3", "EFS"], var.domain)
    error_message = "Domain must be either S3 or EFS"
  }
}

variable "logging_role_arn" {
  description = "ARN of IAM role for CloudWatch logging"
  type        = string
}

variable "structured_log_destinations" {
  description = "Set of CloudWatch Log Group ARNs (with :*) for structured JSON logging"
  type        = list(string)
  default     = null
}

variable "security_policy_name" {
  description = "Specifies the name of the security policy that is attached to the server"
  type        = string
  default     = "TransferSecurityPolicy-2024-01"
}

variable "endpoint_details" {
  description = "The virtual private cloud (VPC) endpoint settings for your server"
  type = object({
    vpc_id                 = optional(string)
    subnet_ids             = optional(list(string))
    address_allocation_ids = optional(list(string))
    security_group_ids     = optional(list(string))
  })
  default = null
}

variable "workflow_details" {
  description = "Workflow details triggered on file upload and partial upload events"
  type = object({
    on_upload = optional(object({
      execution_role = string
      workflow_id    = string
    }))
    on_partial_upload = optional(object({
      execution_role = string
      workflow_id    = string
    }))
  })
  default = null
}

# -----------------------------------------------------------------------------------------
# Transfer User Variables
# -----------------------------------------------------------------------------------------
variable "user_name" {
  description = "Name of the SFTP user"
  type        = string
}

variable "user_role_arn" {
  description = "ARN of IAM role for the Transfer Family user to access S3"
  type        = string
}

variable "user_policy" {
  description = "A scope-down policy for restricting user access to specific S3 prefixes"
  type        = string
  default     = null
}

variable "home_directory" {
  description = "Landing directory (home directory) for the user"
  type        = string
}

variable "home_directory_type" {
  description = "Type of landing directory: PATH or LOGICAL"
  type        = string
  default     = "LOGICAL"
  validation {
    condition     = contains(["PATH", "LOGICAL"], var.home_directory_type)
    error_message = "Home directory type must be either PATH or LOGICAL"
  }
}

variable "home_directory_mappings" {
  description = "Logical directory mappings for the user"
  type = list(object({
    entry  = string
    target = string
  }))
  default = []
}

# -----------------------------------------------------------------------------------------
# SSH Key Variables
# -----------------------------------------------------------------------------------------
variable "create_ssh_key" {
  description = "Whether to create and register an SSH key for the user"
  type        = bool
  default     = true
}

variable "ssh_public_key" {
  description = "SSH public key for the user authentication"
  type        = string
  sensitive   = true
  default     = null
}

# -----------------------------------------------------------------------------------------
# Common Variables
# -----------------------------------------------------------------------------------------
variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}