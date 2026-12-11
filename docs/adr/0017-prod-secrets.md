# DR-17 · PROD secrets in Parameter Store, synced by External Secrets

**Status:** Accepted · Fri 11 Dec 2026 · Builds on DR-3

**Problem.** PROD needs five secrets (JWT key, four database passwords) and the Flux deploy key. No secret may be in Git, an image or the Terraform state, and a full rebuild must find them with no manual step.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Parameter Store SecureStrings + External Secrets Operator** (chosen) | Encrypted, free tier, allowed by the guideline; values survive `terraform destroy`; the pods read the same Secret `fitops-secrets` as in DEV | One more add-on in the cluster (installed by Flux with Helm) |
| Create the parameters with Terraform | Everything in one tool | The values would be stored in plain text in the Terraform state |
| Kubernetes Secret YAML in Git (encrypted with SOPS) | No AWS call | A key to manage and share; easy to leak; not the guideline's store |
| AWS Secrets Manager | Built-in rotation | Costs per secret per month; not needed yet |

**Decision.** `scripts/set-secrets.sh` writes the values from files outside the repo (`~/.fitops/`) as SecureStrings under `/trainee-30251/fitops/`. External Secrets, installed from `platform/prod`, reads them with a `SecretStore` and an `ExternalSecret` and creates `fitops-secrets` every hour. The Flux deploy key is read once by cloud-init, because Flux must reach Git before External Secrets exists.

**Why.** Git holds only the names; the values live in one encrypted place that a rebuild does not touch.

**Consequences.** No automatic rotation. Changing a database password needs the same change inside PostgreSQL (the users are created once, on an empty disk).
