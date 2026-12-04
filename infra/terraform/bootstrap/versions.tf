terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Local state for now. On Day 7 this stack also creates the state bucket
  # and its state is migrated into it (terraform init -migrate-state).
}
