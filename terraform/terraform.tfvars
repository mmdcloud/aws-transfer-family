region         = "us-east-1"
sftp_user_name = "sftp-user"

# -----------------------------------------------------------------------------------------
# Production Configuration Options
# -----------------------------------------------------------------------------------------
# 1. Supply client-generated public key (recommended for production to prevent private key in state)
# ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI... user@company.com"

# 2. VPC Endpoint Configuration (Restricting SFTP port 22 access via Security Group)
# enable_vpc_endpoint = false
# vpc_id              = "vpc-xxxxxxxx"
# subnet_ids          = ["subnet-xxxxxxxx", "subnet-yyyyyyyy"]
# allowed_cidr_blocks = ["203.0.113.0/24"] # Authorized partner/client IP CIDRs

# 3. Observability & Alerting
# log_retention_days                 = 90
# alert_email                        = "secops@company.com"
# alarm_auth_failure_threshold       = 5
# alarm_transfer_error_threshold     = 3
# alarm_partial_upload_threshold     = 3
# alarm_high_egress_bytes_threshold  = 1073741824 # 1 GB / 5 min
# alarm_high_ingress_bytes_threshold = 5368709120 # 5 GB / 5 min
# enable_inactivity_alarm            = false

# 4. Managed Workflow Configuration (Enabled by default)
# enable_workflow              = true
# enable_workflow_archive_copy = true
# workflow_archive_prefix      = "processed/"
# workflow_custom_lambda_arn   = "arn:aws:lambda:us-east-1:123456789012:function:sftp-malware-scanner"

# 5. Outbound SFTP Connector (Set enable_sftp_connector = true and provide partner details)
# enable_sftp_connector       = true
# connector_url               = "sftp://sftp.partner.example.com"
# connector_trusted_host_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI..."]
# connector_username          = "partner-outbound-user"
# connector_private_key       = "-----BEGIN OPENSSH PRIVATE KEY-----\n...\n-----END OPENSSH PRIVATE KEY-----"

# 6. Transfer Family Web App (Requires AWS IAM Identity Center enabled in the region)
# enable_web_app                        = true
# web_app_identity_center_instance_arn  = "arn:aws:sso:::instance/ssoins-xxxxxxxxxxxxxxxx"
# web_app_create_access_grants_instance = true
# web_app_portal_title                  = "Enterprise Secure File Transfer Portal"
# web_app_access_grants = {
#   sftp_team = {
#     grantee_type       = "DIRECTORY_GROUP"
#     grantee_identifier = "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
#     permission         = "READWRITE"
#     s3_sub_prefix      = "home/*"
#   }
# }
