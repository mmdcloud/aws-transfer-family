variable "topic_name" {}
variable "subscriptions" {
  type = list(object({
    protocol = string
    endpoint = string
  }))
  default = []
}
variable "kms_master_key_id" {
  description = "The ID of an AWS-managed customer master key (CMK) for Amazon SNS or a custom CMK"
  type        = string
  default     = "alias/aws/sns"
}
variable "tags" {
  type    = map(string)
  default = {}
}