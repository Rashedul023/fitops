# Daily export (#660684, BR-08): role-exporter, used by the CronJob deploy/overlays/prod/export-cronjob.yaml.
# The pod gets the server's node-role credentials from the instance metadata, then switches to
# role-exporter (AWS profile "exporter": role_arn + credential_source), like the backup job.
# Allowed: read and write the raw bucket (it reads its watermark there; no delete, the bucket is
# versioned and never edited) and read the two Databricks parameters. Nothing else.

locals {
  raw_bucket = "${local.prefix}-s3-data-raw"
}

data "aws_iam_policy_document" "exporter_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.node.arn] # only the PROD server's role may switch to it
    }
  }
}

resource "aws_iam_role" "exporter" {
  name                 = "${local.prefix}-role-exporter"
  description          = "Daily export job: write raw files to data-raw, read the Databricks host and token"
  assume_role_policy   = data.aws_iam_policy_document.exporter_trust.json
  permissions_boundary = local.permissions_boundary_arn
  max_session_duration = 3600

  tags = { Name = "${local.prefix}-role-exporter" }
}

data "aws_iam_policy_document" "exporter" {
  statement {
    sid       = "ListRaw"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.raw_bucket}"]
  }
  statement {
    sid       = "ReadWriteRaw"
    actions   = ["s3:PutObject", "s3:GetObject", "s3:AbortMultipartUpload"]
    resources = ["arn:aws:s3:::${local.raw_bucket}/*"]
  }
  statement {
    sid     = "DatabricksParameters"
    actions = ["ssm:GetParameter"]
    resources = [
      "arn:aws:ssm:${var.region}:${local.account_id}:parameter/${local.owner}/${var.project}/databricks-host",
      "arn:aws:ssm:${var.region}:${local.account_id}:parameter/${local.owner}/${var.project}/databricks-token",
    ]
  }
}

resource "aws_iam_role_policy" "exporter" {
  name   = "${local.prefix}-policy-exporter"
  role   = aws_iam_role.exporter.id
  policy = data.aws_iam_policy_document.exporter.json
}

# The node role may switch to role-exporter (a separate policy, so iam.tf keeps its shape)
resource "aws_iam_role_policy" "node_assume_exporter" {
  name = "${local.prefix}-policy-node-assume-exporter"
  role = aws_iam_role.node.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AssumeExporterRole"
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = aws_iam_role.exporter.arn
    }]
  })
}

output "exporter_role_arn" {
  description = "role-exporter, used by the daily-export CronJob (profile exporter)"
  value       = aws_iam_role.exporter.arn
}
