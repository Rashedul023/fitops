output "data_raw_bucket" {
  description = "Bucket for the raw daily exports"
  value       = aws_s3_bucket.data_raw.bucket
}
