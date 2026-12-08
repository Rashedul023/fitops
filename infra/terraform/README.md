# Terraform

**Version:** 1.1 · **Date:** 2026-12-08

| Stack | Lifetime | Contains | State |
| --- | --- | --- | --- |
| `bootstrap/` | Whole engagement; destroyed only at handover | S3 buckets `iac-state`, `data-raw`, `backup`; 8 ECR repositories; SNS topic `sns-alerts` + email subscription | `s3://trainee-30251-fitops-s3-iac-state/bootstrap/terraform.tfstate` (after the first apply) |
| `prod/` | Destroy and rebuild freely | network, IAM, EC2 and disk, scheduler, alarms (from Day 7–9) | `s3://trainee-30251-fitops-s3-iac-state/prod/terraform.tfstate` |

All names start with `trainee-30251-fitops-`; the provider adds the four common tags (`Owner`, `Project`, `Environment`, `CostCenter`) and each resource sets `Name`.

```bash
export AWS_PROFILE=fitops
cd infra/terraform/bootstrap
terraform init
terraform plan
terraform apply
```

State and `.terraform/` are never committed (`.gitignore`). Secret values are never in Terraform: `scripts/set-secrets.sh` writes them to Parameter Store.

**Handover order:** destroy `prod/`, then move the bootstrap state back to local (remove `backend.tf`, `terraform init -migrate-state`), then destroy `bootstrap/`.
