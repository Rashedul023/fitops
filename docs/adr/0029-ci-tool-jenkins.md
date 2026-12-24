# DR-29 · CI tool: Jenkins

**Status:** Accepted · Fri 18 Dec 2026 (records the choice made in DR-8 on 2 Dec)

**Problem.** Every change must be tested, built, scanned and pushed once, then promoted to PROD only after my approval. The repository is private on GitHub, the DEV cluster runs in a VM on my laptop (192.168.56.10, not reachable from the internet), and nothing outside may reach the PROD cluster. Tools are my choice, but each needs a reason.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Jenkins in the DEV VM** (chosen) | Runs next to the DEV cluster, so it can check DEV directly; no runner exposed to the internet; free with no minute limits; manual approval step (`input`) before PROD; configuration as code (`ci/`, `Jenkinsfile`) | I run and update it (plugins, Java); several hundred MB of VM memory; only works while the laptop is on; no webhooks from GitHub to a private IP, so it polls Git (about 5 min) |
| GitHub Actions | Built into GitHub; nothing to run; webhooks instant; large marketplace | Hosted runners cannot reach the DEV VM; a self-hosted runner on the laptop brings back the same upkeep; private repo minutes are limited on the free plan; AWS access from GitHub needs an OIDC role, which the academy boundary may not allow |
| GitLab CI | Strong pipelines and environments; built-in registry and approvals | The code lives on GitHub: needs a mirror or a move; hosted runners cannot reach DEV either; a self-hosted GitLab is far too heavy for the VM |

**Decision.** Jenkins 2.580 (LTS) runs in the DEV VM as a systemd service on port 8081 (installed from the Jenkins apt repository by `dev/setup-dev.sh`, configured as code from `dev/jenkins/casc.yaml`), with a multibranch pipeline for the GitHub repository. It tests, builds and Trivy-scans only the changed services (DR-24), pushes to ECR as role-ci through user-ci (DR-23), commits the new digest to the dev overlay, waits for DEV to pass, asks for my approval, then commits the same digest to the prod overlay (DR-25). Flux deploys from Git (DR-8).

**Why.** The pipeline has to check DEV after every deploy, and DEV is only reachable from inside the laptop. Jenkins sits there already, needs no public endpoint and no extra cloud service, and costs nothing per minute. Its approval step gives the "PROD only after my approval" rule directly.

**Consequences.** Builds run only while the laptop and VM are on; Jenkins polls GitHub instead of getting webhooks (I click "Scan Multibranch Pipeline Now" when in a hurry). I keep Jenkins and its plugins updated, back up its configuration through Git, and refresh the DEV ECR token after the VM was halted (runbook 4.11). If the project moved to a team, GitHub Actions with a self-hosted runner would be the next step.
