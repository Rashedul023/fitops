# Backups (#660680, DR-30): data can always be brought back.
#  1. Logical: a Kubernetes CronJob (deploy/overlays/prod/backup-cronjob.yaml) runs pg_dump for each
#     database every working evening and uploads the files to the backup bucket AS role-backup.
#     The pod gets the server's node-role credentials from the instance metadata, then switches
#     to role-backup (AWS CLI profile "backup", role_arn + credential_source).
#  2. Disk: a small Lambda (lambda/snapshot.py), started by EventBridge Scheduler at 19:00 on working
#     days, snapshots the root disk and keeps the newest 3. It finds the disk by its Name tag, so the
#     server itself is not changed. (Data Lifecycle Manager would be simpler, but trainees may not
#     create DLM policies: dlm:TagResource is denied.)
# The bucket (versioned, encrypted, objects expire after 14 days) is made by bootstrap/.

locals {
  backup_bucket = "${local.prefix}-s3-backup"
}

# ---------------------------------------------------------------- role-backup (used by the CronJob)

data "aws_iam_policy_document" "backup_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.node.arn] # only the PROD server's role may switch to it
    }
  }
}

resource "aws_iam_role" "backup" {
  name                 = "${local.prefix}-role-backup"
  description          = "PostgreSQL backup job: write and read dumps under postgres/ in the backup bucket"
  assume_role_policy   = data.aws_iam_policy_document.backup_trust.json
  permissions_boundary = local.permissions_boundary_arn
  max_session_duration = 3600

  tags = { Name = "${local.prefix}-role-backup" }
}

data "aws_iam_policy_document" "backup" {
  statement {
    sid       = "ListPostgresPrefix"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${local.backup_bucket}"]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["postgres/*", "postgres/"]
    }
  }
  statement {
    sid = "PostgresDumps"
    # GetObject for the restore test (Week 4); no DeleteObject: old dumps expire by the bucket lifecycle
    actions   = ["s3:PutObject", "s3:GetObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
    resources = ["arn:aws:s3:::${local.backup_bucket}/postgres/*"]
  }
}

resource "aws_iam_role_policy" "backup" {
  name   = "${local.prefix}-policy-backup"
  role   = aws_iam_role.backup.id
  policy = data.aws_iam_policy_document.backup.json
}

# The node role may switch to role-backup (a separate policy, so iam.tf keeps its shape)
resource "aws_iam_role_policy" "node_assume_backup" {
  name = "${local.prefix}-policy-node-assume-backup"
  role = aws_iam_role.node.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AssumeBackupRole"
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = aws_iam_role.backup.arn
    }]
  })
}

# ---------------------------------------------------------------- daily disk snapshot (Lambda)

data "archive_file" "snapshot" {
  type        = "zip"
  source_file = "${path.module}/lambda/snapshot.py"
  output_path = "${path.module}/.build/snapshot.zip" # .build/ is git-ignored
}

resource "aws_iam_role" "snapshot" {
  name                 = "${local.prefix}-role-snapshot"
  description          = "Snapshot Lambda: daily snapshot of my PROD root disk, keep the newest 3"
  assume_role_policy   = data.aws_iam_policy_document.lambda_trust.json # from probe.tf
  permissions_boundary = local.permissions_boundary_arn

  tags = { Name = "${local.prefix}-role-snapshot" }
}

data "aws_iam_policy_document" "snapshot" {
  statement {
    sid       = "Read"
    actions   = ["ec2:DescribeVolumes", "ec2:DescribeSnapshots"]
    resources = ["*"]
  }
  statement {
    sid       = "SnapshotOwnVolume"
    actions   = ["ec2:CreateSnapshot"]
    resources = ["arn:aws:ec2:${var.region}:${local.account_id}:volume/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:ResourceTag/Owner"
      values   = [local.owner]
    }
  }
  statement {
    sid       = "NewSnapshot"
    actions   = ["ec2:CreateSnapshot"]
    resources = ["arn:aws:ec2:${var.region}::snapshot/*"]
  }
  statement {
    sid       = "TagWhileCreating"
    actions   = ["ec2:CreateTags"]
    resources = ["arn:aws:ec2:${var.region}::snapshot/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"
      values   = ["CreateSnapshot"]
    }
  }
  statement {
    sid       = "DeleteOwnSnapshots"
    actions   = ["ec2:DeleteSnapshot"]
    resources = ["arn:aws:ec2:${var.region}::snapshot/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:ResourceTag/Owner"
      values   = [local.owner]
    }
  }
  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.snapshot.arn}:*"]
  }
}

resource "aws_iam_role_policy" "snapshot" {
  name   = "${local.prefix}-policy-snapshot"
  role   = aws_iam_role.snapshot.id
  policy = data.aws_iam_policy_document.snapshot.json
}

resource "aws_cloudwatch_log_group" "snapshot" {
  name              = "/aws/lambda/${local.prefix}-lambda-snapshot"
  retention_in_days = 7

  tags = { Name = "/aws/lambda/${local.prefix}-lambda-snapshot" }
}

resource "aws_lambda_function" "snapshot" {
  function_name    = "${local.prefix}-lambda-snapshot"
  description      = "Daily snapshot of the FitOps PROD root disk - keep the newest 3"
  role             = aws_iam_role.snapshot.arn
  runtime          = "python3.13"
  handler          = "snapshot.handler"
  filename         = data.archive_file.snapshot.output_path
  source_code_hash = data.archive_file.snapshot.output_base64sha256
  timeout          = 60
  memory_size      = 128
  architectures    = ["arm64"]

  environment {
    variables = {
      VOLUME_NAME   = "${local.prefix}-ebs-root-01"
      SNAPSHOT_NAME = "${local.prefix}-snap-root"
      OWNER         = local.owner
      PROJECT       = var.project
      KEEP          = "3"
    }
  }

  tags = { Name = "${local.prefix}-lambda-snapshot" }

  depends_on = [aws_cloudwatch_log_group.snapshot, aws_iam_role_policy.snapshot]
}

resource "aws_iam_role" "snapshot_scheduler" {
  name                 = "${local.prefix}-role-snapshot-scheduler"
  description          = "EventBridge Scheduler calls the snapshot Lambda"
  assume_role_policy   = data.aws_iam_policy_document.scheduler_trust.json # from iam.tf
  permissions_boundary = local.permissions_boundary_arn

  tags = { Name = "${local.prefix}-role-snapshot-scheduler" }
}

resource "aws_iam_role_policy" "snapshot_scheduler" {
  name = "${local.prefix}-policy-snapshot-scheduler"
  role = aws_iam_role.snapshot_scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "InvokeSnapshot"
      Effect   = "Allow"
      Action   = "lambda:InvokeFunction"
      Resource = aws_lambda_function.snapshot.arn
    }]
  })
}

resource "aws_scheduler_schedule" "snapshot" {
  name        = "${local.prefix}-schedule-snapshot"
  group_name  = aws_scheduler_schedule_group.main.name
  description = "Daily root-disk snapshot at 19:00 Dhaka on working days, after the 18:45 pg_dump"
  state       = var.snapshot_enabled && var.schedules_enabled ? "ENABLED" : "DISABLED"

  schedule_expression          = "cron(0 19 ? * MON-FRI *)"
  schedule_expression_timezone = "Asia/Dhaka"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.snapshot.arn
    role_arn = aws_iam_role.snapshot_scheduler.arn

    retry_policy {
      maximum_retry_attempts       = 2
      maximum_event_age_in_seconds = 1200
    }
  }
}

output "backups" {
  description = "Backup role, bucket path and the snapshot Lambda"
  value = {
    role_backup = aws_iam_role.backup.arn
    dumps       = "s3://${local.backup_bucket}/postgres/"
    snapshot    = "${aws_lambda_function.snapshot.function_name} ${aws_scheduler_schedule.snapshot.schedule_expression} ${aws_scheduler_schedule.snapshot.state}"
  }
}

variable "snapshot_enabled" {
  description = "Daily root-disk snapshot. Off: the academy ISOLATION policy denies ec2:CreateSnapshot to trainees (EC2NotMineEC2). Turn on if that changes."
  type        = bool
  default     = false
}
