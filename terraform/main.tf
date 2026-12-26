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
          "logs:DescribeLogStreams",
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
# Transfer family configuration
# -----------------------------------------------------------------------------------------
module "transfer_family" {
  source = "./modules/transfer-family"

  # Server Configuration
  server_name                 = "sftp-server"
  identity_provider_type      = "SERVICE_MANAGED"
  protocols                   = ["SFTP"]
  endpoint_type               = var.enable_vpc_endpoint ? "VPC" : "PUBLIC"
  domain                      = "S3"
  logging_role_arn            = module.transfer_logging_role.arn
  structured_log_destinations = ["${module.transfer_logs.arn}:*"]
  security_policy_name        = "TransferSecurityPolicy-2024-01"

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
# Observability: SNS Alert Topic, Structured Log Metric Filters & CloudWatch Alarms
# -----------------------------------------------------------------------------------------
resource "aws_sns_topic" "transfer_alerts" {
  name              = "aws-transfer-family-alerts"
  kms_master_key_id = "alias/aws/sns"

  tags = {
    Name        = "aws-transfer-family-alerts"
    Environment = "production"
  }
}

resource "aws_sns_topic_subscription" "alert_email" {
  count     = var.alert_email != null && var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.transfer_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

locals {
  effective_alarm_actions = distinct(concat([aws_sns_topic.transfer_alerts.arn], var.alarm_sns_topic_arns))
}

# Log Metric Filter: Authentication Failures from Structured JSON Logs
resource "aws_cloudwatch_log_metric_filter" "auth_failures" {
  name           = "sftp-auth-failures"
  log_group_name = module.transfer_logs.name
  pattern        = "{ $.activity-type = \"AUTH_FAILURE\" }"

  metric_transformation {
    name      = "AuthFailures"
    namespace = "TransferFamily/CustomMetrics"
    value     = "1"
  }
}

# Log Metric Filter: Transfer / Operation Errors from Structured JSON Logs
resource "aws_cloudwatch_log_metric_filter" "transfer_errors" {
  name           = "sftp-transfer-errors"
  log_group_name = module.transfer_logs.name
  pattern        = "{ $.activity-type = \"ERROR\" }"

  metric_transformation {
    name      = "TransferErrors"
    namespace = "TransferFamily/CustomMetrics"
    value     = "1"
  }
}

# 1. Security Alarm: Brute-Force / Repeated Authentication Failures
module "transfer_auth_failure_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  alarm_name          = "sftp-auth-failures-high"
  alarm_description   = "Triggers when SFTP authentication failures exceed threshold (potential brute-force attempt)"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.auth_failures.metric_transformation[0].name
  namespace           = aws_cloudwatch_log_metric_filter.auth_failures.metric_transformation[0].namespace
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_auth_failure_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions          = {}
}

# 2. Operational Alarm: SFTP Transfer / Permission / Storage Errors
module "transfer_error_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  alarm_name          = "sftp-transfer-errors-high"
  alarm_description   = "Triggers when SFTP sessions encounter ERROR events (S3 permission issues, KMS failures, or aborted operations)"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.transfer_errors.metric_transformation[0].name
  namespace           = aws_cloudwatch_log_metric_filter.transfer_errors.metric_transformation[0].namespace
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_transfer_error_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions          = {}
}

# 3. Pipeline Alarm: On-Upload Managed Workflow Failures
module "transfer_workflow_upload_failed_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  count               = var.enable_workflow ? 1 : 0
  alarm_name          = "sftp-on-upload-workflow-failed"
  alarm_description   = "Triggers immediately when a post-upload managed workflow execution fails"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "OnUploadExecutionsFailed"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 4. Pipeline Alarm: On-Partial-Upload Managed Workflow Failures
module "transfer_workflow_partial_failed_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  count               = var.enable_workflow ? 1 : 0
  alarm_name          = "sftp-on-partial-upload-workflow-failed"
  alarm_description   = "Triggers when an on-partial-upload managed workflow execution fails"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "OnPartialUploadExecutionsFailed"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 5. Reliability Alarm: Spike in Interrupted / Partial File Uploads
module "transfer_partial_upload_spike_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  count               = var.enable_workflow ? 1 : 0
  alarm_name          = "sftp-partial-uploads-spike"
  alarm_description   = "Triggers when multiple interrupted/partial SFTP uploads occur within 5 minutes"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "OnPartialUploadExecutionsStarted"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_partial_upload_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 6. Security / Cost Alarm: Abnormal High Egress (BytesOut)
module "transfer_high_egress_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  alarm_name          = "sftp-high-egress-bytes-out"
  alarm_description   = "Triggers when SFTP outbound download volume exceeds threshold (potential data exfiltration or unexpected bulk download)"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "BytesOut"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_high_egress_bytes_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 7. Cost / Flood Alarm: Abnormal High Ingress (BytesIn)
module "transfer_high_ingress_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  alarm_name          = "sftp-high-ingress-bytes-in"
  alarm_description   = "Triggers when SFTP inbound upload volume exceeds threshold in 5 minutes"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "BytesIn"
  namespace           = "AWS/Transfer"
  period              = 300
  statistic           = "Sum"
  threshold           = var.alarm_high_ingress_bytes_threshold
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 8. SLA Alarm (Optional): Zero Uploads Over 24 Hours (Missed Partner Feed)
module "transfer_inactivity_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  count               = var.enable_inactivity_alarm ? 1 : 0
  alarm_name          = "sftp-zero-uploads-24h"
  alarm_description   = "Triggers if zero files are uploaded to the SFTP server over a 24-hour period"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FilesIn"
  namespace           = "AWS/Transfer"
  period              = 86400
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "breaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions = {
    ServerId = module.transfer_family.server_id
  }
}

# 9. Outbound SFTP Connector Error Alarm (Enabled when connector is active)
resource "aws_cloudwatch_log_metric_filter" "connector_errors" {
  count          = var.enable_sftp_connector ? 1 : 0
  name           = "sftp-connector-errors"
  log_group_name = module.transfer_connector[0].connector_log_group_name
  pattern        = "?ERROR ?FAILED"

  metric_transformation {
    name      = "ConnectorErrors"
    namespace = "TransferFamily/CustomMetrics"
    value     = "1"
  }
}

module "transfer_connector_error_alarm" {
  source              = "./modules/cloudwatch/cloudwatch-alarm"
  count               = var.enable_sftp_connector ? 1 : 0
  alarm_name          = "sftp-connector-errors-high"
  alarm_description   = "Triggers when the outbound SFTP connector logs transfer or connection failures"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.connector_errors[0].metric_transformation[0].name
  namespace           = aws_cloudwatch_log_metric_filter.connector_errors[0].metric_transformation[0].namespace
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.effective_alarm_actions
  ok_actions          = local.effective_alarm_actions
  dimensions          = {}
}