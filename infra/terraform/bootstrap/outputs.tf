output "buckets" {
  description = "Bucket names"
  value       = { for k, b in aws_s3_bucket.this : k => b.bucket }
}

output "data_raw_bucket" {
  description = "Bucket for the raw daily exports"
  value       = aws_s3_bucket.this["data-raw"].bucket
}

output "state_bucket" {
  description = "Bucket that holds the Terraform state of both stacks"
  value       = aws_s3_bucket.this["iac-state"].bucket
}

output "ecr_repositories" {
  description = "Image repository URLs"
  value       = { for k, r in aws_ecr_repository.this : k => r.repository_url }
}

output "alerts_topic_arn" {
  description = "SNS topic for all alerts"
  value       = aws_sns_topic.alerts.arn
}
