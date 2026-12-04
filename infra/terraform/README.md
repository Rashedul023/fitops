# Terraform

| Stack | Lifetime | Contains (so far) |
| --- | --- | --- |
| `bootstrap/` | Whole engagement; destroyed only at handover | S3 bucket for raw daily exports |

```bash
cd infra/terraform/bootstrap
terraform init
terraform plan
terraform apply
```

Uses the AWS CLI profile in `AWS_PROFILE` (`fitops`). State is local for now and must never be committed.
