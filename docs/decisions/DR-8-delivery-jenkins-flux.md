# DR-8 · Delivery: Jenkins for CI, Flux for GitOps deployment

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** Changes must reach DEV and then PROD only through pipelines, with approval before PROD and easy rollback, without exposing PROD.

**Options.**

| Option | How it works | Pros | Cons |
| --- | --- | --- | --- |
| **Jenkins CI + Flux** (chosen) | Jenkins builds and commits the digest; Flux in each cluster pulls from Git and applies | Pull-based, nothing exposed; ~200 MB; rebuilt clusters deploy themselves; installs Helm add-ons | No built-in web UI (use `flux get` and Grafana) |
| Argo CD | Same GitOps idea, with a web UI | Excellent UI; popular | Several hundred MB up to ~1 GB on a 4 GB server |
| Jenkins runs `kubectl apply` | Push from CI | Simple to understand | Exposes the Kubernetes API or a PROD kubeconfig; no redeploy after rebuild; drift never corrected |

**Decision.** Jenkins (in the DEV VM) tests, builds, scans and pushes only the changed service, then commits the new image **digest** to the dev overlay. Flux in DEV deploys it. After my approval, Jenkins commits the same digest to the prod overlay and Flux in PROD deploys it. Rollback is a `git revert` of that commit.

**Why.** Nothing outside can reach the PROD cluster; every PROD change is a commit; a rebuilt cluster deploys itself from Git; manual changes are put back.

**Consequences.** Jenkins never touches a cluster; PROD verification runs through AWS Systems Manager. In an emergency, `flux suspend` before any manual fix. Fallback if Flux blocks Checkpoint 2: Jenkins applies the same `deploy/overlays/*` through AWS Systems Manager (`kubectl apply -k` on the server), decided by Tuesday 8 Dec evening.
