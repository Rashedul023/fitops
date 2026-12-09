# Roles for AWS services, never access keys on servers.
# Every role: name trainee-30251-…, the academy permissions boundary, and the Owner tag
# (default_tags sends it in the create request, which the academy policy requires).

# ---------------------------------------------------------------- node role: the PROD server

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name                 = "${local.prefix}-role-node"
  description          = "FitOps PROD server: SSM, ECR pull, own parameters, CloudWatch, own buckets, alerts"
  assume_role_policy   = data.aws_iam_policy_document.ec2_trust.json
  permissions_boundary = local.permissions_boundary_arn

  tags = {
    Name = "${local.prefix}-role-node"
  }
}

# Session Manager and Run Command: admin without SSH
resource "aws_iam_role_policy_attachment" "node_ssm" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "node" {
  # Pull images from my ECR repositories
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    sid = "EcrPullOwnImages"
    actions = [
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchCheckLayerAvailability",
    ]
    resources = ["arn:aws:ecr:${var.region}:${local.account_id}:repository/${local.prefix}-ecr-*"]
  }

  # Secrets (External Secrets) and the Flux deploy key, only under my path
  statement {
    sid       = "ReadOwnParameters"
    actions   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
    resources = ["arn:aws:ssm:${var.region}:${local.account_id}:parameter/${local.owner}/${var.project}/*"]
  }

  # CloudWatch agent: container and host logs (7 days) and host metrics
  statement {
    sid = "WriteOwnLogs"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:PutRetentionPolicy",
      "logs:DescribeLogStreams",
    ]
    resources = [
      "arn:aws:logs:${var.region}:${local.account_id}:log-group:/${local.owner}/${var.project}/*",
      "arn:aws:logs:${var.region}:${local.account_id}:log-group:/${local.owner}/${var.project}/*:log-stream:*",
    ]
  }
  statement {
    sid = "AgentReads"
    actions = [
      "logs:DescribeLogGroups",
      "cloudwatch:PutMetricData",
      "ec2:DescribeTags",
      "ec2:DescribeInstances",
      "ec2:DescribeVolumes",
    ]
    resources = ["*"]
  }

  # Backups and daily exports (Week 4)
  statement {
    sid     = "OwnDataBuckets"
    actions = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [
      "arn:aws:s3:::${local.prefix}-s3-backup",
      "arn:aws:s3:::${local.prefix}-s3-data-raw",
    ]
  }
  statement {
    sid     = "OwnDataObjects"
    actions = ["s3:GetObject", "s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
    resources = [
      "arn:aws:s3:::${local.prefix}-s3-backup/*",
      "arn:aws:s3:::${local.prefix}-s3-data-raw/*",
    ]
  }

  # Alertmanager sends alerts to my topic (Week 3)
  statement {
    sid       = "PublishAlerts"
    actions   = ["sns:Publish"]
    resources = ["arn:aws:sns:${var.region}:${local.account_id}:${local.prefix}-sns-alerts"]
  }
}

resource "aws_iam_role_policy" "node" {
  name   = "${local.prefix}-policy-node"
  role   = aws_iam_role.node.id
  policy = data.aws_iam_policy_document.node.json
}

# How an EC2 instance "wears" the role (used on Day 8)
resource "aws_iam_instance_profile" "node" {
  name = "${local.prefix}-profile-node"
  role = aws_iam_role.node.name

  tags = {
    Name = "${local.prefix}-profile-node"
  }
}

# ---------------------------------------------------------------- scheduler role: night stop, morning start

data "aws_iam_policy_document" "scheduler_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name                 = "${local.prefix}-role-scheduler"
  description          = "EventBridge Scheduler: start and stop my own PROD instance"
  assume_role_policy   = data.aws_iam_policy_document.scheduler_trust.json
  permissions_boundary = local.permissions_boundary_arn

  tags = {
    Name = "${local.prefix}-role-scheduler"
  }
}

data "aws_iam_policy_document" "scheduler" {
  # Only instances tagged Owner = trainee-30251 (the instance itself is created on Day 8)
  statement {
    sid       = "StartStopOwnInstances"
    actions   = ["ec2:StartInstances", "ec2:StopInstances"]
    resources = ["arn:aws:ec2:${var.region}:${local.account_id}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "ec2:ResourceTag/Owner"
      values   = [local.owner]
    }
  }
}

resource "aws_iam_role_policy" "scheduler" {
  name   = "${local.prefix}-policy-scheduler"
  role   = aws_iam_role.scheduler.id
  policy = data.aws_iam_policy_document.scheduler.json
}
