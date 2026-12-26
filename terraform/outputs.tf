output "sftp_server_endpoint" {
  description = "Public or VPC DNS endpoint for the SFTP server"
  value       = module.transfer_family.server_endpoint
}

output "sftp_server_id" {
  description = "AWS Transfer Family Server ID"
  value       = module.transfer_family.server_id
}

output "s3_bucket_id" {
  description = "Target S3 bucket ID for SFTP storage"
  value       = module.storage_bucket.id
}

output "s3_bucket_arn" {
  description = "Target S3 bucket ARN"
  value       = module.storage_bucket.arn
}

output "cloudwatch_log_group_arn" {
  description = "CloudWatch log group ARN capturing SFTP access logs"
  value       = module.transfer_logs.arn
}

output "alerts_sns_topic_arn" {
  description = "SNS Topic ARN receiving all CloudWatch Transfer Family alarm notifications"
  value       = aws_sns_topic.transfer_alerts.arn
}

output "cloudwatch_alarm_names" {
  description = "List of active CloudWatch alarm names monitoring the SFTP infrastructure"
  value = compact([
    module.transfer_auth_failure_alarm.name,
    module.transfer_error_alarm.name,
    var.enable_workflow ? module.transfer_workflow_upload_failed_alarm[0].name : "",
    var.enable_workflow ? module.transfer_workflow_partial_failed_alarm[0].name : "",
    var.enable_workflow ? module.transfer_partial_upload_spike_alarm[0].name : "",
    module.transfer_high_egress_alarm.name,
    module.transfer_high_ingress_alarm.name,
    var.enable_inactivity_alarm ? module.transfer_inactivity_alarm[0].name : "",
    var.enable_sftp_connector ? module.transfer_connector_error_alarm[0].name : ""
  ])
}

output "sftp_security_group_id" {
  description = "ID of the security group attached to the VPC endpoint (null if VPC endpoint is disabled)"
  value       = var.enable_vpc_endpoint ? module.sftp_sg[0].id : null
}

output "on_upload_workflow_id" {
  description = "AWS Transfer Family Workflow ID triggered on completed uploads"
  value       = var.enable_workflow ? module.transfer_workflow[0].on_upload_workflow_id : null
}

output "on_partial_upload_workflow_id" {
  description = "AWS Transfer Family Workflow ID triggered on partial/interrupted uploads"
  value       = var.enable_workflow ? module.transfer_workflow[0].on_partial_upload_workflow_id : null
}

output "sftp_connector_id" {
  description = "ID of the outbound SFTP Connector (null if disabled)"
  value       = var.enable_sftp_connector ? module.transfer_connector[0].connector_id : null
}

output "sftp_connector_arn" {
  description = "ARN of the outbound SFTP Connector (null if disabled)"
  value       = var.enable_sftp_connector ? module.transfer_connector[0].connector_arn : null
}

output "web_app_id" {
  description = "ID of the Transfer Family Web App (null if disabled)"
  value       = var.enable_web_app ? module.transfer_web_app[0].web_app_id : null
}

output "web_app_access_endpoint" {
  description = "HTTPS browser URL for the Transfer Family Web App (null if disabled)"
  value       = var.enable_web_app ? module.transfer_web_app[0].access_endpoint : null
}

output "sftp_private_key" {
  description = "Auto-generated private key for testing/dev fallback (null when client-provided key is used)"
  value       = length(tls_private_key.tls_private_key) > 0 ? tls_private_key.tls_private_key[0].private_key_pem : null
  sensitive   = true
}