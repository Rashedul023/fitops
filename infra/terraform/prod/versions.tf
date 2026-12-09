terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # State in the bucket made by bootstrap/, locked with an S3 lock file (DR-14).
  backend "s3" {
    bucket       = "trainee-30251-fitops-s3-iac-state"
    key          = "prod/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
