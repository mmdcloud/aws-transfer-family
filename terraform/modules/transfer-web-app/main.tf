# -----------------------------------------------------------------------------------------
# Discover IAM Identity Center Instance if not explicitly provided
# -----------------------------------------------------------------------------------------
data "aws_ssoadmin_instances" "this" {
  count = var.identity_center_instance_arn == null ? 1 : 0
}

locals {
  effective_identity_center_arn = var.identity_center_instance_arn != null ? var.identity_center_instance_arn : data.aws_ssoadmin_instances.this[0].arns[0]
  manage_sg                     = var.enable_vpc_endpoint && length(var.vpc_security_group_ids) == 0
  effective_sg_ids              = var.enable_vpc_endpoint ? (local.manage_sg ? [module.web_app_sg[0].id] : var.vpc_security_group_ids) : []
}

# -----------------------------------------------------------------------------------------
# IAM Identity Bearer Role for Transfer Family Web App
# -----------------------------------------------------------------------------------------
resource "aws_iam_role" "identity_bearer" {
  name        = "${var.web_app_name}-identity-bearer-role"
  description = "Identity bearer role enabling Transfer Family Web App to exchange Identity Center tokens for S3 Access Grants"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "transfer.amazonaws.com"
        }
        Action = [
          "sts:AssumeRole",
          "sts:SetContext"
        ]
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_policy" "identity_bearer" {
  name        = "${var.web_app_name}-identity-bearer-policy"
  description = "Grants Transfer Family Web App permission to obtain S3 Access Grants credentials"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowS3AccessGrantsDataAccess"
        Effect = "Allow"
        Action = [
          "s3:GetDataAccess",
          "s3:ListCallerAccessGrants",
          "s3:ListAccessGrantsInstances"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowIdentityCenterTokenExchange"
        Effect = "Allow"
        Action = [
          "sso-oauth:CreateTokenWithIAM"
        ]
        Resource = "*"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "identity_bearer" {
  role       = aws_iam_role.identity_bearer.name
  policy_arn = aws_iam_policy.identity_bearer.arn
}

# -----------------------------------------------------------------------------------------
# Amazon S3 Access Grants (Fine-grained Identity Center authorization for Web App)
# -----------------------------------------------------------------------------------------
resource "aws_s3control_access_grants_instance" "this" {
  count               = var.manage_s3_access_grants && var.create_access_grants_instance ? 1 : 0
  identity_center_arn = local.effective_identity_center_arn

  tags = merge(
    var.tags,
    {
      Name = "${var.web_app_name}-access-grants-instance"
    }
  )
}

resource "aws_iam_role" "access_grants_location" {
  count       = var.manage_s3_access_grants ? 1 : 0
  name        = "${var.web_app_name}-s3-access-grants-location-role"
  description = "IAM role assumed by S3 Access Grants to vend scoped credentials for the SFTP bucket"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "access-grants.s3.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_policy" "access_grants_location" {
  count       = var.manage_s3_access_grants ? 1 : 0
  name        = "${var.web_app_name}-s3-access-grants-location-policy"
  description = "Least-privilege S3 permissions for the registered S3 Access Grants location"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid    = "AllowS3LocationAccess"
          Effect = "Allow"
          Action = [
            "s3:GetObject",
            "s3:PutObject",
            "s3:DeleteObject",
            "s3:GetObjectVersion",
            "s3:DeleteObjectVersion",
            "s3:ListBucket",
            "s3:GetBucketLocation"
          ]
          Resource = [
            var.bucket_arn,
            "${var.bucket_arn}/*"
          ]
        }
      ],
      var.kms_key_arn != null ? [
        {
          Sid    = "AllowKMSAccess"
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

resource "aws_iam_role_policy_attachment" "access_grants_location" {
  count      = var.manage_s3_access_grants ? 1 : 0
  role       = aws_iam_role.access_grants_location[0].name
  policy_arn = aws_iam_policy.access_grants_location[0].arn
}

resource "aws_s3control_access_grants_location" "this" {
  count          = var.manage_s3_access_grants ? 1 : 0
  iam_role_arn   = aws_iam_role.access_grants_location[0].arn
  location_scope = "s3://${var.bucket_id}"

  tags = merge(
    var.tags,
    {
      Name = "${var.web_app_name}-bucket-location"
    }
  )

  depends_on = [
    aws_s3control_access_grants_instance.this,
    aws_iam_role_policy_attachment.access_grants_location
  ]
}

resource "aws_s3control_access_grant" "grants" {
  for_each = var.manage_s3_access_grants ? var.access_grants : {}

  access_grants_location_id = aws_s3control_access_grants_location.this[0].access_grants_location_id
  permission                = each.value.permission

  dynamic "access_grants_location_configuration" {
    for_each = each.value.s3_sub_prefix != null && each.value.s3_sub_prefix != "" ? [each.value.s3_sub_prefix] : []
    content {
      s3_sub_prefix = access_grants_location_configuration.value
    }
  }

  grantee {
    grantee_type       = each.value.grantee_type
    grantee_identifier = each.value.grantee_identifier
  }

  tags = merge(
    var.tags,
    {
      Name = "${var.web_app_name}-grant-${each.key}"
    }
  )
}

# -----------------------------------------------------------------------------------------
# Optional VPC Security Group for Web App HTTPS Endpoint
# -----------------------------------------------------------------------------------------
module "web_app_sg" {
  source = "../security-groups"
  count  = local.manage_sg ? 1 : 0

  name   = "${var.web_app_name}-sg"
  vpc_id = var.vpc_id

  ingress_rules = [
    {
      description     = "Allow HTTPS access to Transfer Family Web App from authorized CIDRs"
      from_port       = 443
      to_port         = 443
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

  tags = merge(
    var.tags,
    {
      Name = "${var.web_app_name}-security-group"
    }
  )
}

# -----------------------------------------------------------------------------------------
# AWS Transfer Family Web App
# -----------------------------------------------------------------------------------------
resource "aws_transfer_web_app" "this" {
  web_app_endpoint_policy = var.endpoint_policy

  identity_provider_details {
    identity_center_config {
      instance_arn = local.effective_identity_center_arn
      role         = aws_iam_role.identity_bearer.arn
    }
  }

  web_app_units {
    provisioned = var.provisioned_units
  }

  dynamic "endpoint_details" {
    for_each = var.enable_vpc_endpoint ? [1] : []
    content {
      vpc {
        vpc_id             = var.vpc_id
        subnet_ids         = var.subnet_ids
        security_group_ids = local.effective_sg_ids
      }
    }
  }

  tags = merge(
    var.tags,
    {
      Name = var.web_app_name
    }
  )

  depends_on = [aws_iam_role_policy_attachment.identity_bearer]
}

# -----------------------------------------------------------------------------------------
# Web App Portal Customization (Title, Logo, Favicon)
# -----------------------------------------------------------------------------------------
resource "aws_transfer_web_app_customization" "this" {
  count        = var.enable_customization ? 1 : 0
  web_app_id   = aws_transfer_web_app.this.web_app_id
  title        = var.portal_title
  logo_file    = var.logo_file_base64
  favicon_file = var.favicon_file_base64
}

# -----------------------------------------------------------------------------------------
# S3 Bucket CORS Configuration scoped strictly to the Web App Origin
# -----------------------------------------------------------------------------------------
locals {
  web_app_origin = startswith(aws_transfer_web_app.this.access_endpoint, "https://") ? trimsuffix(aws_transfer_web_app.this.access_endpoint, "/") : "https://${trimsuffix(aws_transfer_web_app.this.access_endpoint, "/")}"
}

resource "aws_s3_bucket_cors_configuration" "web_app" {
  count  = var.configure_bucket_cors ? 1 : 0
  bucket = var.bucket_id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "PUT", "POST", "DELETE", "HEAD"]
    allowed_origins = [local.web_app_origin]
    expose_headers = [
      "last-modified",
      "content-length",
      "etag",
      "x-amz-server-side-encryption",
      "x-amz-request-id",
      "x-amz-id-2"
    ]
    max_age_seconds = 3000
  }
}
