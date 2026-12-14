# DR-23 · Jenkins reaches AWS through a CI user that can only assume role-ci

**Status:** Accepted · Mon 14 Dec 2026 · Replaces "CI role via GitHub OIDC" in the Week 3 plan

**Problem.** Jenkins runs in the DEV VM on my laptop and must push images to ECR. GitHub OIDC only works for GitHub Actions, and Jenkins' own OIDC would need an issuer URL that AWS can reach. My VM isn't public. So Jenkins needs some stored AWS credential.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **IAM user `trainee-30251-fitops-user-ci` that can only assume `role-ci`; role-ci can only push to my ECR repositories** (chosen) | Least privilege; a build works with 1-hour role credentials; the key is made by CLI, so it's never in Git or Terraform state; it can be deleted on its own | Still one long-lived key, in `dev/.secrets/` (git-ignored); rotated by hand |
| OIDC (GitHub Actions or a Jenkins OIDC issuer) | No stored key | Not possible: Jenkins isn't GitHub Actions, and the VM isn't reachable from AWS |
| My own IAM key in Jenkins | Nothing to create | My full rights inside CI; one leak exposes everything I can do |
| Jenkins builds and scans only; I push from my laptop | No AWS key in the VM | A manual step; "built once by CI" isn't true |

**Decision.** Terraform (bootstrap stack, `ci.tf`) creates `user-ci` (with the academy boundary), its single permission `sts:AssumeRole` on `role-ci`, and `role-ci` (ECR login plus push and describe on the 8 `trainee-30251-fitops-ecr-*` repositories, maximum session 1 hour). The access key is made once with `aws iam create-access-key` straight into `dev/.secrets/jenkins.env`. Jenkins holds it as a masked credential, `aws-ci-user`. `ci/push.sh` assumes role-ci before every push and uses a throw-away Docker login folder.

**Fallback.** If the academy boundary denies `iam:CreateUser`, set `ci_create_user = false` and put my own user ARN in `ci_trusted_arns`. Jenkins then holds my key, but every build still only uses role-ci. This is recorded on #660665 if used.

**Why.** It's the smallest permission that lets CI push, and it fits the rule "no secrets in code, images or Git".

**Consequences.** The key is deleted with the user at the handover destroy (`force_destroy`). To rotate it: create a new key, update `dev/.secrets/jenkins.env`, run `setup-dev.sh --step jenkins`, delete the old key. Pulling the same images into DEV (Tuesday) will need a pull credential too, which will be added to this role or to a separate one.
