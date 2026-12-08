terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # State: created with local state, then migrated into the bucket this stack
  # creates (see backend.tf; DR-14).
}
