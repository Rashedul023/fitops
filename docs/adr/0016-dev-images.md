# DR-16 · DEV images built inside the VM until Jenkins

**Status:** Replaced by DR-25 (Tue 15 Dec 2026): DEV now pulls the same ECR images as PROD

**Problem.** FitOps must run in DEV on Day 6, but Jenkins does not build and publish images until Week 3, and the DEV VM has no AWS credentials to pull from ECR.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Build in the VM and import into k3s** (chosen) | No registry, no credentials, works offline; one script (`dev/load-images.sh`) | Tag `dev` instead of a digest; DEV and PROD images are built separately for now |
| Pull from ECR in DEV | Same image as PROD | AWS credentials inside the VM and a token refresh, before ECR even exists (Day 7) |
| A local registry in the VM | Normal pull flow | One more service to run and secure |

**Decision.** `dev/load-images.sh` builds the five images with Docker in the VM and imports them into k3s's container store. The dev overlay uses tag `dev` with `imagePullPolicy: Never`, so k3s never tries a registry.

**Why.** It unblocks DEV today with the least new moving parts.

**Consequences.** DEV is not yet provably the same build as PROD. In Week 3 Jenkins builds once, pushes to ECR and commits the same digest to both overlays (TSD 8.4); this record is then replaced.
