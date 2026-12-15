# CI access to AWS for Jenkins (#660665, DR-23).
#
# Jenkins (in the DEV VM) holds the key of ONE IAM user. That user can do one thing:
# assume role-ci. role-ci can log in to ECR and push to my own repositories, nothing else.
# During a build Jenkins works only with role-ci's 1-hour credentials.
#
# In the bootstrap stack (not prod) because, like the ECR repositories, it must survive a
# PROD rebuild. The access key is NOT made here, so it never lands in Terraform state:
# it is made once with "aws iam create-access-key" (DAY10-STEPS.md).

variable "ci_create_user" {
  description = "Create the CI IAM user. Set false only if the academy boundary denies iam:CreateUser (then see ci_trusted_arns)."
  type        = bool
  default     = true
}

variable "ci_trusted_arns" {
  description = "Extra IAM users allowed to assume role-ci (fallback when ci_create_user = false: my own IAM user ARN)."
  type        = list(string)
  default     = []
}

data "aws_caller_identity" "ci" {}

locals {
  ci_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.ci.account_id}:policy/BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY"
  ci_trusted      = concat(aws_iam_user.ci[*].arn, var.ci_trusted_arns)
}

# ---------------------------------------------------------------- the user Jenkins logs in as

resource "aws_iam_user" "ci" {
  count                = var.ci_create_user ? 1 : 0
  name                 = "${local.prefix}-user-ci"
  permissions_boundary = local.ci_boundary_arn
  force_destroy        = true # handover destroy also deletes its access key

  tags = {
    Name = "${local.prefix}-user-ci"
  }
}

data "aws_iam_policy_document" "ci_user" {
  statement {
    sid       = "OnlyAssumeRoleCi"
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.ci.arn]
  }
}

resource "aws_iam_user_policy" "ci" {
  count  = var.ci_create_user ? 1 : 0
  name   = "${local.prefix}-policy-user-ci"
  user   = aws_iam_user.ci[0].name
  policy = data.aws_iam_policy_document.ci_user.json
}

# ---------------------------------------------------------------- the role a build works with

data "aws_iam_policy_document" "ci_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = local.ci_trusted
    }
  }
}

resource "aws_iam_role" "ci" {
  name                 = "${local.prefix}-role-ci"
  description          = "Jenkins: ECR push/pull to trainee-30251-fitops repositories, find the PROD IP"
  assume_role_policy   = data.aws_iam_policy_document.ci_trust.json
  permissions_boundary = local.ci_boundary_arn
  max_session_duration = 3600 # 1 hour, longer than any build

  tags = {
    Name = "${local.prefix}-role-ci"
  }
}

data "aws_iam_policy_document" "ci" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # this action has no resource ARN
  }
  statement {
    sid       = "FindProdServer"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"] # Describe actions have no resource ARN; read-only (verify-prod.sh finds the PROD IP)
  }
  statement {
    sid = "EcrPushOwnRepos"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
    ]
    resources = [for r in aws_ecr_repository.this : r.arn] # my 8 repositories, nothing else
  }
}

resource "aws_iam_role_policy" "ci" {
  name   = "${local.prefix}-policy-ci"
  role   = aws_iam_role.ci.id
  policy = data.aws_iam_policy_document.ci.json
}

output "ci_role_arn" {
  description = "Role Jenkins assumes for ECR pushes"
  value       = aws_iam_role.ci.arn
}

output "ci_user_name" {
  description = "IAM user whose access key Jenkins holds (empty when ci_create_user = false)"
  value       = try(aws_iam_user.ci[0].name, "")
}
