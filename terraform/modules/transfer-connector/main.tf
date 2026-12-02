locals {
  create_secret = var.user_secret_id == null || var.user_secret_id == ""

  secret_payload = jsonencode(merge(
    var.connector_username != null && var.connector_username != "" ? { Username = var.connector_username } : {},
    var.connector_private_key != null && var.connector_private_key != "" ? { PrivateKey = var.connector_private_key } : {},
    var.connector_password != null && var.connector_password != "" ? { Password = var.connector_password } : {}
  ))

  effective_secret_arn = local.create_secret ? aws_secretsmanager_secret.connector_credentials[0].arn : var.user_secret_id
  effective_secret_id  = local.create_secret ? aws_secretsmanager_secret.connector_credentials[0].id : var.user_secret_id
}

# -----------------------------------------------------------------------------------------
# AWS Secrets Manager Secret for Outbound SFTP Connector Credentials
# -----------------------------------------------------------------------------------------
resource "aws_secretsmanager_secret" "connector_credentials" {
  count                   = local.create_secret ? 1 : 0
  name_prefix             = "aws/transfer/${var.connector_name}-"
  description             = "Credentials for AWS Transfer Family SFTP Connector (${var.connector_name})"
  recovery_window_in_days = var.secret_recovery_window_days
  kms_key_id              = var.kms_key_arn

  tags = merge(
    var.tags,
    {
      Name = "${var.connector_name}-secret"
    }
  )
}

resource "aws_secretsmanager_secret_version" "connector_credentials" {
  count         = local.create_secret ? 1 : 0
  secret_id     = aws_secretsmanager_secret.connector_credentials[0].id
  secret_string = local.secret_payload
}

# -----------------------------------------------------------------------------------------
# CloudWatch Log Group & Logging Role for SFTP Connector
# -----------------------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "connector_logs" {
  name              = "/aws/transfer/${var.connector_name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(
    var.tags,
    {
      Name = "/aws/transfer/${var.connector_name}"
    }
  )
}

resource "aws_iam_role" "connector_logging" {
  name        = "${var.connector_name}-logging-role"
  description = "Allows AWS Transfer Family SFTP Connector to write audit logs to CloudWatch"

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

  tags = var.tags
}

resource "aws_iam_policy" "connector_logging" {
  name        = "${var.connector_name}-logging-policy"
  description = "CloudWatch Logs permissions for AWS Transfer Family SFTP Connector"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowConnectorCloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.connector_logs.arn}:*"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "connector_logging" {
  role       = aws_iam_role.connector_logging.name
  policy_arn = aws_iam_policy.connector_logging.arn
}

# -----------------------------------------------------------------------------------------
# IAM Access Role for SFTP Connector (Secrets Manager + S3 Storage + Optional KMS)
# -----------------------------------------------------------------------------------------
resource "aws_iam_role" "connector_access" {
  name        = "${var.connector_name}-access-role"
  description = "Least-privilege IAM role for AWS Transfer Family SFTP Connector"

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

  tags = var.tags
}

resource "aws_iam_policy" "connector_access" {
  name        = "${var.connector_name}-access-policy"
  description = "Grants SFTP Connector access to Secrets Manager credentials and S3 storage"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "AllowReadConnectorSecret"
          Effect   = "Allow"
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = [local.effective_secret_arn]
        },
        {
          Sid    = "AllowS3BucketListing"
          Effect = "Allow"
          Action = [
            "s3:ListBucket",
            "s3:GetBucketLocation"
          ]
          Resource = [var.s3_bucket_arn]
        },
        {
          Sid    = "AllowS3ObjectTransfers"
          Effect = "Allow"
          Action = [
            "s3:PutObject",
            "s3:GetObject",
            "s3:DeleteObject",
            "s3:GetObjectVersion"
          ]
          Resource = ["${var.s3_bucket_arn}/*"]
        }
      ],
      var.kms_key_arn != null ? [
        {
          Sid    = "AllowKMSForSecretAndS3"
          Effect = "Allow"
          Action = [
            "kms:Decrypt",
            "kms:GenerateDataKey",
            "kms:DescribeKey"
          ]
          Resource = [var.kms_key_arn]
        }
      ] : []
    )
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "connector_access" {
  role       = aws_iam_role.connector_access.name
  policy_arn = aws_iam_policy.connector_access.arn
}

# -----------------------------------------------------------------------------------------
# AWS Transfer Family SFTP Connector
# -----------------------------------------------------------------------------------------
resource "aws_transfer_connector" "this" {
  access_role          = aws_iam_role.connector_access.arn
  logging_role         = aws_iam_role.connector_logging.arn
  security_policy_name = var.security_policy_name
  url                  = var.vpc_lattice_resource_configuration_arn == null ? var.url : null

  sftp_config {
    trusted_host_keys = var.trusted_host_keys
    user_secret_id    = local.effective_secret_id
  }

  dynamic "egress_config" {
    for_each = var.vpc_lattice_resource_configuration_arn != null ? [1] : []
    content {
      vpc_lattice {
        resource_configuration_arn = var.vpc_lattice_resource_configuration_arn
        port_number                = var.vpc_lattice_port_number
      }
    }
  }

  tags = merge(
    var.tags,
    {
      Name = var.connector_name
    }
  )

  depends_on = [
    aws_iam_role_policy_attachment.connector_access,
    aws_iam_role_policy_attachment.connector_logging,
    aws_secretsmanager_secret_version.connector_credentials
  ]
}
