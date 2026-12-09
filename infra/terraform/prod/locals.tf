locals {
  prefix     = "trainee-${var.trainee_id}-${var.project}" # trainee-30251-fitops
  owner      = "trainee-${var.trainee_id}"                # trainee-30251
  account_id = data.aws_caller_identity.current.account_id

  common_tags = {
    Owner       = local.owner
    Project     = var.project
    Environment = "prod"
    CostCenter  = "bjit-academy-ysd6-devops-cloud-final-project"
  }

  # Set by the academy; AWS refuses to create a role without it.
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY"
}
