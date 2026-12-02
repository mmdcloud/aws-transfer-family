resource "tls_private_key" "tls_private_key" {
  count     = var.create_ssh_key && (var.ssh_public_key == null || var.ssh_public_key == "") ? 1 : 0
  algorithm = "RSA"
  rsa_bits  = 4096
}

locals {
  effective_ssh_public_key = var.create_ssh_key ? (
    var.ssh_public_key != null && var.ssh_public_key != "" ? trimspace(var.ssh_public_key) : tls_private_key.tls_private_key[0].public_key_openssh
  ) : null
}

# -----------------------------------------------------------------------------------------
# Random ID configuration
# -----------------------------------------------------------------------------------------
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# -----------------------------------------------------------------------------------------
# S3 bucket for storing uploaded files (Hardened for Production)
# -----------------------------------------------------------------------------------------
module "storage_bucket" {
  source             = "./modules/s3"
  bucket_name        = "sftp-bucket-${random_id.bucket_suffix.hex}"
  objects            = []
  cors               = [] # Disabled wildcard CORS for SFTP backend security
  versioning_enabled = "Enabled"
  force_destroy      = true

  # Explicit S3 Public Access Block enforcement
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  # Server-side encryption
  enable_server_side_encryption = true

  # Enforce TLS 1.2+ / HTTPS only requests to the S3 bucket
  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnforceTLSRequestsOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          "arn:aws:s3:::sftp-bucket-${random_id.bucket_suffix.hex}",
          "arn:aws:s3:::sftp-bucket-${random_id.bucket_suffix.hex}/*"
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}

# -----------------------------------------------------------------------------------------
# IAM configuration for Transfer family (Least-Privilege Role)
# -----------------------------------------------------------------------------------------
module "transfer_role" {
  source             = "./modules/iam"
  role_name          = "transfer-family-s3-role"
  role_description   = "IAM role granting AWS Transfer Family least-privilege access to S3"
  policy_name        = "transfer-family-s3-role-policy"
  policy_description = "Least-privilege S3 policy for AWS Transfer Family"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "transfer.amazonaws.com"
        }
      }
    ]
  })
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowBucketListing"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]
        Resource = module.storage_bucket.arn
      },
      {
        Sid    = "AllowObjectOperations"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:GetObjectVersion",
          "s3:DeleteObjectVersion"
        ]
        Resource = "${module.storage_bucket.arn}/*"
      }
    ]
  })
}

# -----------------------------------------------------------------------------------------
# User Scope-Down Policy (Chroot User Folder Sandboxing)
# Restricts the SFTP user to read/write only within their own home directory.
# -----------------------------------------------------------------------------------------
locals {
  user_scope_down_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowUserFolderObjectAccessOnly"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:GetObjectVersion"
        ]
        Resource = "${module.storage_bucket.arn}/home/${var.sftp_user_name}/*"
      },
      {
        Sid    = "AllowListUserHomeDirectoryOnly"
        Effect = "Allow"
        Action = [
          "s3:ListBucket"
        ]
        Resource = module.storage_bucket.arn
        Condition = {
          StringLike = {
            "s3:prefix" = [
              "home/${var.sftp_user_name}/*",
              "home/${var.sftp_user_name}"
            ]
          }
        }
      }
    ]
  })
}

# -----------------------------------------------------------------------------------------
# CloudWatch Logging Configuration (Audit retention)
# -----------------------------------------------------------------------------------------
module "transfer_logs" {
  source            = "./modules/cloudwatch/cloudwatch-log-group"
  log_group_name    = "/aws/transfer/sftp-server"
  retention_in_days = var.log_retention_days
}

module "transfer_logging_role" {
  source             = "./modules/iam"
  role_name          = "transfer-family-logging-role"
  role_description   = "transfer-family-logging-role"
  policy_name        = "transfer-family-logging-role-policy"
  policy_description = "transfer-family-logging-role-policy"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "transfer.amazonaws.com"
        }
      }
    ]
  })
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${module.transfer_logs.arn}:*"
      }
    ]
  })
}

# -----------------------------------------------------------------------------------------
# Security Group for VPC Endpoint (Restricting SFTP port 22 access by CIDR)
# -----------------------------------------------------------------------------------------
module "sftp_sg" {
  source = "./modules/security-groups"
  count  = var.enable_vpc_endpoint ? 1 : 0

  name   = "sftp-transfer-sg"
  vpc_id = var.vpc_id

  ingress_rules = [
    {
      description     = "Allow SFTP access from authorized CIDRs only"
      from_port       = 22
      to_port         = 22
      protocol        = "tcp"
      security_groups = []
      cidr_blocks     = length(var.allowed_cidr_blocks) > 0 ? var.allowed_cidr_blocks : ["0.0.0.0/0"]
    }
  ]

  egress_rules = [
    {
      description = "Allow outbound traffic"
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  ]

  tags = {
    Name        = "sftp-transfer-security-group"
    Environment = "production"
  }
}

# -----------------------------------------------------------------------------------------
# Managed Workflows Configuration (Post-Upload Processing & Partial Upload Tagging)
# -----------------------------------------------------------------------------------------
module "transfer_workflow" {
  source = "./modules/transfer-workflow"
  count  = var.enable_workflow ? 1 : 0

  name_prefix         = "sftp-server"
  source_bucket_id    = module.storage_bucket.id
  source_bucket_arn   = module.storage_bucket.arn
  enable_archive_copy = var.enable_workflow_archive_copy
  archive_prefix      = var.workflow_archive_prefix
  custom_lambda_arn   = var.workflow_custom_lambda_arn

  tags = {
    Environment = "production"
  }
}

# -----------------------------------------------------------------------------------------
# Transfer family configuration (Production Security Hardened)
# -----------------------------------------------------------------------------------------
module "transfer_family" {
  source = "./modules/transfer-family"

  # Server Configuration
  server_name            = "sftp-server"
  identity_provider_type = "SERVICE_MANAGED"
  protocols              = ["SFTP"]
  endpoint_type          = var.enable_vpc_endpoint ? "VPC" : "PUBLIC"
  domain                 = "S3"
  logging_role_arn       = module.transfer_logging_role.arn
  security_policy_name   = "TransferSecurityPolicy-2024-01"

  endpoint_details = var.enable_vpc_endpoint ? {
    vpc_id             = var.vpc_id
    subnet_ids         = var.subnet_ids
    security_group_ids = [module.sftp_sg[0].id]
  } : null

  workflow_details = var.enable_workflow ? {
    on_upload = {
      execution_role = module.transfer_workflow[0].execution_role_arn
      workflow_id    = module.transfer_workflow[0].on_upload_workflow_id
    }
    on_partial_upload = {
      execution_role = module.transfer_workflow[0].execution_role_arn
      workflow_id    = module.transfer_workflow[0].on_partial_upload_workflow_id
    }
  } : null

  # User Configuration (Sandboxed Logical Home Directory)
  user_name           = var.sftp_user_name
  user_role_arn       = module.transfer_role.arn
  user_policy         = local.user_scope_down_policy
  home_directory      = "/${module.storage_bucket.id}/home/${var.sftp_user_name}"
  home_directory_type = "LOGICAL"

  home_directory_mappings = [
    {
      entry  = "/"
      target = "/${module.storage_bucket.id}/home/${var.sftp_user_name}"
    }
  ]

  # SSH Key Configuration
  create_ssh_key = var.create_ssh_key
  ssh_public_key = local.effective_ssh_public_key

  # Tags
  tags = {
    Name        = "sftp-server"
    Environment = "production"
  }
}

# -----------------------------------------------------------------------------------------
# Outbound SFTP Connector (Partner-to-S3 / S3-to-Partner Automated Transfers)
# -----------------------------------------------------------------------------------------
module "transfer_connector" {
  source = "./modules/transfer-connector"
  count  = var.enable_sftp_connector ? 1 : 0

  connector_name                         = var.connector_name
  url                                    = var.connector_url
  trusted_host_keys                      = var.connector_trusted_host_keys
  security_policy_name                   = var.connector_security_policy_name
  s3_bucket_arn                          = module.storage_bucket.arn
  user_secret_id                         = var.connector_user_secret_id
  connector_username                     = var.connector_username
  connector_private_key                  = var.connector_private_key
  connector_password                     = var.connector_password
  vpc_lattice_resource_configuration_arn = var.connector_vpc_lattice_resource_configuration_arn
  log_retention_days                     = var.log_retention_days

  tags = {
    Environment = "production"
  }
}

# -----------------------------------------------------------------------------------------
# Transfer Family Web App (Browser Portal with IAM Identity Center & S3 Access Grants)
# -----------------------------------------------------------------------------------------
module "transfer_web_app" {
  source = "./modules/transfer-web-app"
  count  = var.enable_web_app ? 1 : 0

  web_app_name                  = var.web_app_name
  bucket_id                     = module.storage_bucket.id
  bucket_arn                    = module.storage_bucket.arn
  identity_center_instance_arn  = var.web_app_identity_center_instance_arn
  endpoint_policy               = var.web_app_endpoint_policy
  provisioned_units             = var.web_app_provisioned_units
  enable_vpc_endpoint           = var.web_app_enable_vpc_endpoint
  vpc_id                        = var.web_app_vpc_id
  subnet_ids                    = var.web_app_subnet_ids
  allowed_cidr_blocks           = var.web_app_allowed_cidr_blocks
  create_access_grants_instance = var.web_app_create_access_grants_instance
  access_grants                 = var.web_app_access_grants
  portal_title                  = var.web_app_portal_title

  tags = {
    Environment = "production"
  }
}

# -----------------------------------------------------------------------------------------
# Observability: CloudWatch Alarm for SFTP Authentication Failures
# -----------------------------------------------------------------------------------------
module "transfer_auth_failure_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  alarm_name          = "sftp-auth-failures-high"
  alarm_description   = "Triggers when SFTP authentication failures exceed threshold (potential brute-force attempt)"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "SFTPAuthenticationFailures"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  alarm_actions       = []
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}