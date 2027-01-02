# SNS Topic for alerts and notifications
resource "aws_sns_topic" "topic" {
  name              = var.topic_name
  kms_master_key_id = var.kms_master_key_id
  tags              = var.tags
}

# SNS Subscription
resource "aws_sns_topic_subscription" "subscription" {
  count     = length(var.subscriptions)
  topic_arn = aws_sns_topic.topic.arn
  protocol  = var.subscriptions[count.index].protocol
  endpoint  = var.subscriptions[count.index].endpoint
}
