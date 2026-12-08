# Step 5 (after the first apply): rename this file to backend.tf, then run
#   terraform init -migrate-state
# The bootstrap state then lives in the bucket this stack created (DR-14).
terraform {
  backend "s3" {
    bucket       = "trainee-30251-fitops-s3-iac-state"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true # S3 native locking: no DynamoDB table (Terraform >= 1.10)
  }
}
