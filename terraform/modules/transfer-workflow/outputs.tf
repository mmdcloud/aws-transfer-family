output "on_upload_workflow_id" {
  description = "ID of the on-upload AWS Transfer Family workflow"
  value       = aws_transfer_workflow.on_upload.id
}

output "on_upload_workflow_arn" {
  description = "ARN of the on-upload AWS Transfer Family workflow"
  value       = aws_transfer_workflow.on_upload.arn
}

output "on_partial_upload_workflow_id" {
  description = "ID of the on-partial-upload AWS Transfer Family workflow"
  value       = aws_transfer_workflow.on_partial_upload.id
}

output "on_partial_upload_workflow_arn" {
  description = "ARN of the on-partial-upload AWS Transfer Family workflow"
  value       = aws_transfer_workflow.on_partial_upload.arn
}

output "execution_role_arn" {
  description = "ARN of the IAM execution role for Transfer Family workflows"
  value       = aws_iam_role.workflow_execution.arn
}
