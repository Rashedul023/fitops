# DR-21 · ECR login for k3s with a refreshed pull Secret

**Status:** Accepted · Fri 11 Dec 2026 · Replaces "kubelet image credential provider" in TSD v1

**Problem.** k3s in PROD must pull private images from ECR. An ECR login token lasts 12 hours.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **`ecr-pull` docker-registry Secret, refreshed by a systemd timer** (chosen) | Small script, easy to see and test; uses the node role | A Secret to keep fresh; the Deployments and CronJobs must list it |
| Kubelet image credential provider (`ecr-credential-provider`) | No Secret; built into the kubelet | Extra binary and config on the node; harder to debug on first boot |
| A long-lived access key | Simple | A key on the server; against the security rules |

**Decision.** cloud-init installs `/usr/local/bin/fitops-ecr-secret` and a timer (90 s after boot, then every 6 h). The prod overlay adds `imagePullSecrets: ecr-pull` to every Deployment; the generator CronJob lists it itself.

**Why.** It works with the node role and is simple to check (`kubectl -n fitops-prod get secret ecr-pull`).

**Consequences.** If the timer stops, pulls fail after 12 h. The TSD is updated to this design.
