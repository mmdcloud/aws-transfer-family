output "web_app_id" {
  description = "Unique identifier of the AWS Transfer Family Web App"
  value       = aws_transfer_web_app.this.web_app_id
}

output "web_app_arn" {
  description = "ARN of the AWS Transfer Family Web App"
  value       = aws_transfer_web_app.this.arn
}

output "access_endpoint" {
  description = "URL endpoint for accessing the AWS Transfer Family Web App"
  value       = aws_transfer_web_app.this.access_endpoint
}

output "application_arn" {
  description = "ARN of the IAM Identity Center application created for the Web App"
  value       = try(aws_transfer_web_app.this.identity_provider_details[0].identity_center_config[0].application_arn, null)
}

output "identity_bearer_role_arn" {
  description = "ARN of the IAM Identity Bearer role for the Web App"
  value       = aws_iam_role.identity_bearer.arn
}

output "access_grants_instance_arn" {
  description = "ARN of the S3 Access Grants instance (if created by this module)"
  value       = try(aws_s3control_access_grants_instance.this[0].access_grants_instance_arn, null)
}

output "access_grants_location_id" {
  description = "ID of the S3 Access Grants location registered for the bucket"
  value       = try(aws_s3control_access_grants_location.this[0].access_grants_location_id, null)
}

output "web_app_security_group_id" {
  description = "ID of the security group created for the Web App VPC endpoint (if managed)"
  value       = try(module.web_app_sg[0].id, null)
}
