locals {
  prefix = "trainee-${var.trainee_id}-${var.project}"

  # Everything that must survive a PROD rebuild. All private, encrypted and versioned.
  #   iac-state : Terraform state of both stacks
  #   data-raw  : raw daily exports, the client's permanent copy (never edited or deleted)
  #   backup    : database backups (pg_dump), kept 14 days
  buckets = toset(["iac-state", "data-raw", "backup"])
}

resource "aws_s3_bucket" "this" {
  for_each      = local.buckets
  bucket        = "${local.prefix}-s3-${each.key}"
  force_destroy = true # allows terraform destroy at handover (empties the bucket first)

  tags = {
    Name = "${local.prefix}-s3-${each.key}"
  }
}

# Every change keeps the old version: protects state, exports and backups from overwrites and mistakes
resource "aws_s3_bucket_versioning" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Nothing in these buckets can ever be made public
resource "aws_s3_bucket_public_access_block" "this" {
  for_each                = aws_s3_bucket.this
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ACLs off: access only through IAM
resource "aws_s3_bucket_ownership_controls" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Backups: keep 14 days; older copies of state: keep 30 days
resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket = aws_s3_bucket.this["backup"].id
  rule {
    id     = "expire-old-backups"
    status = "Enabled"
    filter {}
    expiration {
      days = 14
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
  depends_on = [aws_s3_bucket_versioning.this]
}

resource "aws_s3_bucket_lifecycle_configuration" "iac_state" {
  bucket = aws_s3_bucket.this["iac-state"].id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
  depends_on = [aws_s3_bucket_versioning.this]
}
