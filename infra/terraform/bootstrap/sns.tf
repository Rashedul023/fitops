# All alerts go here: Alertmanager, CloudWatch alarms and the probe (Week 3). Delivered by email.
resource "aws_sns_topic" "alerts" {
  name = "${local.prefix}-sns-alerts"

  tags = {
    Name = "${local.prefix}-sns-alerts"
  }
}

# Each address receives a confirmation email; alerts arrive only after "Confirm subscription"
resource "aws_sns_topic_subscription" "email" {
  for_each  = toset(var.alert_emails)
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = each.value
}
