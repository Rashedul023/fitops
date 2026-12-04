locals {
  prefix = "trainee-${var.trainee_id}-${var.project}"
}

# Raw daily exports: the client's permanent copy (never edited or deleted).
resource "aws_s3_bucket" "data_raw" {
  bucket        = "${local.prefix}-s3-data-raw"
  force_destroy = true # allows terraform destroy at handover

  tags = {
    Name = "${local.prefix}-s3-data-raw"
  }
}

resource "aws_s3_bucket_versioning" "data_raw" {
  bucket = aws_s3_bucket.data_raw.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data_raw" {
  bucket = aws_s3_bucket.data_raw.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "data_raw" {
  bucket                  = aws_s3_bucket.data_raw.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "data_raw" {
  bucket = aws_s3_bucket.data_raw.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
