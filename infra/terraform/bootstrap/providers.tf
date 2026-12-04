provider "aws" {
  region = var.region

  # The four common tags; Name is set on each resource.
  default_tags {
    tags = {
      Owner       = "trainee-${var.trainee_id}"
      Project     = var.project
      Environment = "prod"
      CostCenter  = "bjit-academy-ysd6-devops-cloud-final-project"
    }
  }
}
