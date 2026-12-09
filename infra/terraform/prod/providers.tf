provider "aws" {
  region = var.region

  # The four common tags on every resource; Name is set on each resource.
  # The academy policies refuse to create a VPC, subnet, gateway, route table,
  # security group, instance or volume without Owner in the create request.
  default_tags {
    tags = local.common_tags
  }
}

data "aws_caller_identity" "current" {}
