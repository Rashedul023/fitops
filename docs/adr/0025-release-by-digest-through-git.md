# DR-25 · Releases: one image, pinned by digest in Git, first DEV then PROD after approval

**Status:** Accepted · Tue 15 Dec 2026 · Replaces DR-16 (DEV images built inside the VM)

**Problem.** The same build must run in DEV and then PROD, and a PROD release must need an approval. Flux deploys only what's in Git and reads Git with a read-only key. Jenkins runs in the DEV VM, which can't reach PROD's Kubernetes API (admin access is SSM only).

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Jenkins commits the pushed digests to the DEV overlay, verifies DEV, waits for approval, then commits the same digests to the PROD overlay; Flux deploys both** (chosen) | Git stays the only source of truth; every release is a commit (who, what, when); rollback = `git revert` of the PROD commit; DEV and PROD get exactly the same digest; Flux and its read-only keys stay unchanged | Jenkins needs a write deploy key; promotion commits go straight to main (they change only overlay digest lines) |
| Flux image automation (ImagePolicy + ImageUpdateAutomation) | Standard Flux feature | Each cluster needs a write key and ECR access; a PROD approval step is hard to express |
| Jenkins runs `kubectl set image` on the clusters | Fast | Breaks GitOps (Flux would undo it); PROD's API is not reachable from the VM |
| I copy the digests into a PR by hand | No write key | Not "from the pipeline"; slow; easy to mistype |

**Decision.**
- **Build once:** main builds push to ECR. `ci/promote.sh dev` pins `deploy/overlays/dev` in a fresh clone of main and pushes the commit as "FitOps CI". `ci/verify-dev.sh` then makes Flux apply it and checks that every DEV pod runs the pushed digest and answers with the new version.
- **Approval:** a Jenkins `input` step, only for user `admin`, waiting up to 30 minutes and holding no executor. The approver's name goes into the PROD commit message.
- **PROD:** `ci/promote.sh prod` pins the **same digests** (stashed from the push stage). `ci/verify-prod.sh` finds the PROD IP as role-ci and waits until PROD answers with the new version.
- **DEV pulls from ECR** with a Secret `ecr-pull` refreshed every 6 h by a timer in the VM (CI user → role-ci, which already may pull).
- **Version check:** the frontend's nginx exposes `/api/version/<service>` (exact routes, service name and git SHA only), and the frontend writes `/version.json`.

**Safety.**
- The write key is a separate deploy key, used only in the two promotion steps.
- Checkout and branch discovery keep the read-only key.
- Jenkins' own promotion commits build nothing (`changed-services.sh` skips author "FitOps CI"), so they can't loop.

**Consequences.**
- "Same build in DEV and PROD" (CP2 known gap) is closed.
- `load-images.sh` stays only as an offline fallback.
- A rollback is a revert commit of the PROD promotion. The old digest is still in ECR, since the lifecycle keeps 10 images.
- PROD must be running (07:45–19:30 on working days) for a promotion to verify.
