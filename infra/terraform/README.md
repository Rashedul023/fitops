# Terraform

**Version:** 1.2 · **Date:** 2026-12-09

| Stack | Lifetime | Contains | State |
| --- | --- | --- | --- |
| `bootstrap/` | Whole engagement; destroyed only at handover | S3 buckets `iac-state`, `data-raw`, `backup`; 8 ECR repositories; SNS topic `sns-alerts` + email subscription | `s3://trainee-30251-fitops-s3-iac-state/bootstrap/terraform.tfstate` |
| `prod/` | Destroy and rebuild freely | VPC, public subnet, internet gateway, route table, security group (port 80 in); node role + instance profile; scheduler role. Day 8: EC2 and disk. Day 9: schedules | `s3://trainee-30251-fitops-s3-iac-state/prod/terraform.tfstate` |

All names start with `trainee-30251-fitops-`; the provider adds the four common tags (`Owner`, `Project`, `Environment`, `CostCenter`) and each resource sets `Name`. Every IAM role has the academy permissions boundary.

```bash
export AWS_PROFILE=fitops
cd infra/terraform/<stack>
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

State, plans and `.terraform/` are never committed (`.gitignore`). Secret values are never in Terraform: `scripts/set-secrets.sh` writes them to Parameter Store.

**Handover order:** destroy `prod/`, then move the bootstrap state back to local (remove `backend.tf`, `terraform init -migrate-state`), then destroy `bootstrap/`.
