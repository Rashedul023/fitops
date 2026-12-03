# DR-14 · Terraform: two stacks, state in S3 with native locking

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** PROD must be destroyable and rebuildable at any time without losing images, backups, raw data or the state itself, and two runs must never change the state at once.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Two stacks, S3 state, native locking** (chosen) | Destroying PROD loses nothing; locking with no extra resources; usable from CI | One-time state migration for bootstrap |
| One stack | Simple | Destroying PROD also destroys ECR, backups and the state |
| State on the laptop | No setup | Lost with the laptop; no locking |
| S3 + DynamoDB locking | Well known | Deprecated; extra table |

**Decision.** `bootstrap` (lives all month: state bucket, ECR, backup and data buckets, SNS) and `prod` (destroyable: network, EC2, IAM, scheduler, alarms, probe). State in `s3://trainee-<id>-fitops-s3-iac-state/{bootstrap,prod}/terraform.tfstate` with `use_lockfile = true` (Terraform ≥ 1.10), versioning, encryption and public access blocked. bootstrap is applied once with local state, then migrated into the bucket.

**Why.** `terraform destroy` on prod loses nothing that matters; locking without extra resources; state never in Git.

**Consequences.** At handover, destroy prod first, move bootstrap state back to local, then destroy bootstrap. `terraform force-unlock` only if a crashed run leaves a lock.
