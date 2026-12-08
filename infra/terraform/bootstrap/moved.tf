# The raw-data bucket was written as single resources on Day 4 (#659850).
# These blocks tell Terraform it is now the "data-raw" entry of the for_each map,
# so it is moved in the state instead of destroyed and recreated.
# (If the bucket no longer exists, they do nothing.)
moved {
  from = aws_s3_bucket.data_raw
  to   = aws_s3_bucket.this["data-raw"]
}
moved {
  from = aws_s3_bucket_versioning.data_raw
  to   = aws_s3_bucket_versioning.this["data-raw"]
}
moved {
  from = aws_s3_bucket_server_side_encryption_configuration.data_raw
  to   = aws_s3_bucket_server_side_encryption_configuration.this["data-raw"]
}
moved {
  from = aws_s3_bucket_public_access_block.data_raw
  to   = aws_s3_bucket_public_access_block.this["data-raw"]
}
moved {
  from = aws_s3_bucket_ownership_controls.data_raw
  to   = aws_s3_bucket_ownership_controls.this["data-raw"]
}
