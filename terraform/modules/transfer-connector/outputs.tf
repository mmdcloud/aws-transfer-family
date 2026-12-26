output "connector_id" {
  description = "ID of the AWS Transfer Family SFTP Connector"
  value       = aws_transfer_connector.this.connector_id
}

output "connector_arn" {
  description = "ARN of the AWS Transfer Family SFTP Connector"
  value       = aws_transfer_connector.this.arn
}

output "connector_secret_arn" {
  description = "ARN of the Secrets Manager secret holding connector credentials"
  value       = local.effective_secret_arn
}

output "connector_log_group_arn" {
  description = "CloudWatch log group ARN for connector transfer logs"
  value       = aws_cloudwatch_log_group.connector_logs.arn
}

output "connector_log_group_name" {
  description = "CloudWatch log group name for connector transfer logs"
  value       = aws_cloudwatch_log_group.connector_logs.name
}

output "access_role_arn" {
  description = "IAM access role ARN used by the connector"
  value       = aws_iam_role.connector_access.arn
}
