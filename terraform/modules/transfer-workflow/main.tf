# -----------------------------------------------------------------------------------------
# IAM Execution Role for Transfer Family Workflows
# Grants least-privilege permissions for S3 object operations, versioning, tagging,
# optional KMS decryption/encryption, and optional custom Lambda validation.
# -----------------------------------------------------------------------------------------
locals {
  target_bucket_arn = var.archive_bucket_arn != null ? var.archive_bucket_arn : var.source_bucket_arn
  target_bucket_id  = var.archive_bucket_id != null ? var.archive_bucket_id : var.source_bucket_id

  workflow_bucket_arns = distinct([
    var.source_bucket_arn,
    local.target_bucket_arn
  ])

  workflow_object_arns = distinct([
    "${var.source_bucket_arn}/*",
    "${local.target_bucket_arn}/*"
  ])
}

resource "aws_iam_role" "workflow_execution" {
  name        = "${var.name_prefix}-workflow-execution-role"
  description = "Least-privilege IAM execution role for AWS Transfer Family managed workflows"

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

resource "aws_iam_policy" "workflow_execution" {
  name        = "${var.name_prefix}-workflow-execution-policy"
  description = "Permissions for Transfer Family workflows to tag, copy, and process S3 files"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid    = "AllowBucketLocationAndListing"
          Effect = "Allow"
          Action = [
            "s3:GetBucketLocation",
            "s3:ListBucket",
            "s3:ListBucketVersions"
          ]
          Resource = local.workflow_bucket_arns
        },
        {
          Sid    = "AllowObjectReadWriteAndTagging"
          Effect = "Allow"
          Action = [
            "s3:GetObject",
            "s3:GetObjectVersion",
            "s3:PutObject",
            "s3:DeleteObject",
            "s3:GetObjectTagging",
            "s3:GetObjectVersionTagging",
            "s3:PutObjectTagging",
            "s3:PutObjectVersionTagging"
          ]
          Resource = local.workflow_object_arns
        }
      ],
      var.custom_lambda_arn != null ? [
        {
          Sid      = "AllowCustomLambdaStep"
          Effect   = "Allow"
          Action   = ["lambda:InvokeFunction"]
          Resource = [var.custom_lambda_arn]
        }
      ] : [],
      var.kms_key_arn != null ? [
        {
          Sid    = "AllowKMSForEncryptedS3Objects"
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

resource "aws_iam_role_policy_attachment" "workflow_execution" {
  role       = aws_iam_role.workflow_execution.name
  policy_arn = aws_iam_policy.workflow_execution.arn
}

# -----------------------------------------------------------------------------------------
# On-Upload Managed Workflow (Runs upon completed file upload)
# -----------------------------------------------------------------------------------------
resource "aws_transfer_workflow" "on_upload" {
  description = "Production post-upload workflow: tag ingested objects, optional validation, optional archive copy, and exception isolation"

  steps {
    type = "TAG"
    tag_step_details {
      name                 = "TagIngestedFile"
      source_file_location = "$${original.file}"
      tags {
        key   = "TransferStatus"
        value = "Uploaded"
      }
      tags {
        key   = "ManagedBy"
        value = "AWSTransferWorkflow"
      }
    }
  }

  dynamic "steps" {
    for_each = var.custom_lambda_arn != null ? [var.custom_lambda_arn] : []
    content {
      type = "CUSTOM"
      custom_step_details {
        name                 = "InvokeValidationLambda"
        source_file_location = "$${original.file}"
        target               = steps.value
        timeout_seconds      = var.custom_step_timeout_seconds
      }
    }
  }

  dynamic "steps" {
    for_each = var.enable_archive_copy ? [1] : []
    content {
      type = "COPY"
      copy_step_details {
        name                 = "CopyToArchivePrefix"
        source_file_location = "$${original.file}"
        destination_file_location {
          s3_file_location {
            bucket = local.target_bucket_id
            key    = var.archive_prefix
          }
        }
      }
    }
  }

  on_exception_steps {
    type = "TAG"
    tag_step_details {
      name                 = "TagFailedWorkflowFile"
      source_file_location = "$${original.file}"
      tags {
        key   = "TransferStatus"
        value = "WorkflowFailed"
      }
    }
  }

  tags = merge(
    var.tags,
    {
      Name = "${var.name_prefix}-on-upload-workflow"
    }
  )
}

# -----------------------------------------------------------------------------------------
# On-Partial-Upload Managed Workflow (Runs when SFTP session drops mid-transfer)
# -----------------------------------------------------------------------------------------
resource "aws_transfer_workflow" "on_partial_upload" {
  description = "Production partial-upload workflow: tag incomplete files so downstream pipelines ignore them"

  steps {
    type = "TAG"
    tag_step_details {
      name                 = "TagPartialUpload"
      source_file_location = "$${original.file}"
      tags {
        key   = "UploadStatus"
        value = "Incomplete"
      }
    }
  }

  tags = merge(
    var.tags,
    {
      Name = "${var.name_prefix}-on-partial-upload-workflow"
    }
  )
}
