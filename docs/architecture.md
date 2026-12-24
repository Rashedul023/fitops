# FitOps — Architecture

| | |
| --- | --- |
| Version | 1.1 · updated to the as-built state, Wed 23 Dec 2026 (1.0: design for Checkpoint 1, Fri 4 Dec). Full detail: [Technical Specification 2.0](04-technical-specification.md) |
| Author | Md. Rashedul Islam |
| Diagram | [architecture.drawio](architecture.drawio) (presentation) · [architecture-diagram.md](architecture-diagram.md) (every connection) |
| Related | [Technical Specification](04-technical-specification.md) · [BRD](01-brd.md) · [Project Plan](03-project-plan.md) |

This document explains **how FitOps is put together and why**. The Technical Specification holds the full detail (names, roles, parameters, memory figures); this page is the picture an engineer needs first.

## 1. In one paragraph

FitOps is a gym app made of five small services. It runs on **k3s** in two environments that are built only from code: **DEV** in a Vagrant VM on my laptop and **PROD** on one EC2 server. **Jenkins** tests, builds and scans each changed service once and pushes the image to **ECR**. **Flux** inside each cluster pulls the approved version from **Git** and deploys it (GitOps), so nothing outside ever needs access to the cluster. **Terraform** builds all of AWS; one `terraform apply` brings PROD back from nothing, data included, with no manual step. Prometheus, CloudWatch and an outside probe watch PROD, and every evening a job sends the day's data to **Databricks** for the business report.

## 2. Architecture diagram

![FitOps architecture](architecture.png)

Editable source: [architecture.drawio](architecture.drawio). Every connection: [architecture-diagram.md](architecture-diagram.md).

## 3. The application

| Component | Technology | Owns | Talks to |
| --- | --- | --- | --- |
| frontend | React, served by nginx (non-root) | – | Routes `/api/*` to the four services |
| member-service | Python / FastAPI | `members_db` | Issues JWT tokens |
| membership-service | Python / FastAPI | `billing_db` | Publishes events to Redis |
| class-service | Node.js / Express | `classes_db`, Redis cache | Asks membership-service if a member is active (HTTP); publishes events |
| notification-service | Python / FastAPI | Redis | Consumes events |

**How the services talk:**

- **Trust without calls.** Every service checks the JWT with the shared secret, so no service has to ask member-service "who is this?".
- **Synchronous, when the answer is needed now.** Before a booking, class-service calls `membership-service /internal/members/{id}/active` with a 3-second timeout. If membership-service is down, the booking is refused with a clear 503 instead of hanging.
- **Asynchronous, when it can happen later.** Payments and bookings publish events to the Redis Stream `fitops-events`. notification-service reads them through a **consumer group**: each event goes to one pod, is acknowledged only after it is handled (`XACK`), is picked up by another pod if one crashes (`XAUTOCLAIM`), and is never sent twice (`notified:<id>` key).
- **No overbooking.** A booking locks the class row (`SELECT … FOR UPDATE`) and a unique index blocks a second booking by the same member.
- **Each service keeps its own data.** One PostgreSQL server, but a separate database and user per service; no service can read another's tables.

Every service has `/healthz`, `/readyz`, `/metrics` and `/version`, logs JSON, reads its settings from environment variables, refuses to start without `JWT_SECRET`, and shuts down cleanly on SIGTERM.

## 4. Environments

| | Local | DEV | PROD |
| --- | --- | --- | --- |
| Purpose | Development; Checkpoint 1 | Test copy: every change lands here first | Live for members |
| Where | Docker Desktop | Vagrant VM on the laptop (4 vCPU, 8 GB) | EC2 `t3a.medium` (2 vCPU, 4 GB, 30 GB gp3) |
| Runs on | Docker Compose | k3s, one node | k3s, one node |
| Built by | `docker compose up` | `vagrant up` (shell provisioner) | `terraform apply` (cloud-init) |
| Deployed by | Compose | Flux · `deploy/overlays/dev` | Flux · `deploy/overlays/prod` |
| Secrets | `.env` (git-ignored) | Git-ignored file on the laptop | Parameter Store → External Secrets |
| Replicas | 1 | 1 | 2 for stateless services |
| Address | http://localhost:8080 | http://192.168.56.10 | http://&lt;public IP&gt; |
| Hours | On demand | On demand | Mon–Fri 07:45–19:30 Dhaka (DR-35) |

DEV and PROD run the **same manifests** and the **same image digests**; only the overlay differs (replicas, resources, schedules).

## 5. Building the environments from code

### 5.1 One bootstrap script for both clusters

`scripts/install-k3s-flux.sh` installs a pinned k3s and bootstraps Flux. It runs in both places:

- **DEV:** `vagrant up` runs `dev/provision.sh` automatically, which calls `dev/setup-dev.sh` (Docker, tools, k3s through this script, DEV secrets, Flux, Jenkins). If provisioning stops half-way, `sudo bash /vagrant/dev/setup-dev.sh` inside the VM finishes or repairs it by hand (`--step NAME`, `--check`).
- **PROD:** EC2 cloud-init runs it at first boot.

So DEV really tests the way PROD is built. The script starts with `set -euo pipefail` and checks before it acts (`command -v k3s || …`), so it can run again safely.

### 5.2 AWS in two Terraform stacks

| Stack | Lives | Contains |
| --- | --- | --- |
| `bootstrap` | The whole month | State bucket, ECR repositories, backup and raw-data buckets, SNS topic, CI role |
| `prod` | Destroyed and rebuilt freely | VPC, subnet, internet gateway, security group, EC2, IAM roles, Scheduler, CloudWatch, probe, snapshot Lambda (schedule off) |

What must survive a rebuild (images, backups, raw data) is in `bootstrap`, so destroying `prod` loses nothing. State is in S3 with native locking. Secret values are never in Terraform; they are written to Parameter Store once by a script.


## 6. Delivering changes (CI + GitOps)

### 6.1 What Flux does

Flux is a set of small controllers inside each cluster. Every minute it compares what Git says should run with what is running, and fixes any difference. A change made by hand with `kubectl` is put back.

| Controller | Job |
| --- | --- |
| source-controller | Fetches the repository from GitHub |
| kustomize-controller | Applies `deploy/overlays/dev` or `prod` |
| helm-controller | Installs the third-party add-ons from their Helm charts |

Why it matters here: PROD **pulls** from GitHub, so no Kubernetes API, SSH or kubeconfig is exposed; every PROD change is a commit; and a rebuilt cluster deploys itself.

### 6.2 Release flow

```mermaid
flowchart LR
  pr["PR merged<br/>to main"] --> ci["Jenkins: changed<br/>service only"]
  ci --> t["Tests"] --> b["Build<br/>tag = commit SHA"] --> s{"Trivy:<br/>HIGH/CRITICAL?"}
  s -->|yes| stop["Build fails"]
  s -->|no| push["Push to ECR"] --> d1["Commit digest to<br/>overlays/dev"]
  d1 --> fd["Flux deploys DEV<br/>Jenkins verifies"] --> ok{"My approval"}
  ok --> d2["Same digest to<br/>overlays/prod"] --> fp["Flux deploys PROD<br/>rolling update"]
```

- **Build once, promote by digest:** PROD runs exactly the image that was tested in DEV.
- **Jenkins never touches a cluster.** It writes to ECR and Git; Flux does the deploying. Verification in PROD runs through AWS Systems Manager, not the Kubernetes API.
- **Manifests:** Kustomize for the FitOps services (base + dev/prod overlays); Helm charts, installed by Flux, only for third-party add-ons (Prometheus stack, External Secrets).

## 7. Scaling, rolling updates and rollback

### 7.1 Scaling

| What | How |
| --- | --- |
| Always on | Stateless services run 2 replicas in PROD, so one pod can fail or be replaced while the other serves |
| Automatic | HorizontalPodAutoscaler on class-service (2–4 pods at 70% CPU), using the metrics-server built into k3s. Shown with a short load test |
| Limits (stated honestly) | One server, so scaling adds pods, not machines; node autoscaling is not possible within the AWS guideline. PostgreSQL and Redis run one instance each: replication does not fit in 4 GB |

### 7.2 Rolling update without downtime

- `strategy: RollingUpdate` with `maxUnavailable: 0`, `maxSurge: 1`: old pods keep serving until a new one is ready.
- Readiness probe on `/readyz`: a new pod gets traffic only once it reaches its database or Redis.
- `preStop` sleep plus graceful SIGTERM: requests already in flight finish.
- PodDisruptionBudget `minAvailable: 1` for each stateless service.

Proof: a request loop during a deployment, reported as "N requests, 0 failed".

### 7.3 Rollback

| Case | What happens |
| --- | --- |
| New version never becomes ready | The rollout stalls; old pods keep serving, so members see no outage. Flux marks the deployment failed and an alert fires |
| Deliberate rollback | `git revert` of the PROD digest commit (a Jenkins "Rollback" job does this). Flux deploys the previous digest with the same rolling update |
| Emergency | `flux suspend`, fix, put the fix in Git, `flux resume`. Never `kubectl rollout undo` alone: Flux would undo it |

Database changes are **additive only** (add columns and tables; remove them in a later release), so the previous version always works with the current schema.

## 8. Data and messaging

| Store | Holds | Protected by |
| --- | --- | --- |
| PostgreSQL 17 (StatefulSet, EBS volume) | members, billing, classes | Daily `pg_dump` to S3 (kept 14 days), restored every evening by the restore test; restore-if-empty after a rebuild. No EBS snapshots: the academy policy denies them (DR-30) |
| Redis 8 (StatefulSet, append-only file) | Cache and the `fitops-events` stream | Not backed up: it holds only cache and in-flight events |
| S3 data-raw | Daily exports, never edited | Versioning |

**Why Redis Streams and not RabbitMQ or Kafka:** one stream with one consumer group already gives queueing, acknowledgement, redelivery after a crash and no duplicates. RabbitMQ would add 150–250 MB and another stateful service to back up and monitor on a 4 GB server, for features FitOps does not use.

### Daily business report

```mermaid
flowchart LR
  gen["Generator CronJob<br/>hourly 09:00–18:00"] --> app["FitOps"] --> pg[("PostgreSQL")]
  pg --> exp["Export CronJob 18:30<br/>rows changed since last export"]
  exp --> raw[("S3 data-raw")]
  exp --> vol["Databricks volume"] --> job["fitops-daily job<br/>bronze → checks → silver → gold"]
  job --> dash["Dashboard for the gym"]
  job -->|checks fail| mail["Failure email"]
```

PROD **pushes** to Databricks; Databricks never reads AWS. Silver uses `MERGE` on business keys, so re-running a day gives the same result, and any past day can be re-run.

## 9. Observability

| Layer | Runs where | Catches |
| --- | --- | --- |
| Prometheus, Alertmanager, Grafana (Helm, through Flux; Grafana started only when needed, DR-34) | Inside PROD | Service errors, latency, crash loops, worker down, failed backups or exports, SLO burn |
| CloudWatch agent and alarms | On the server, reported to AWS | Disk, memory, instance health (with automatic recover) |
| Probe Lambda every 5 minutes | Outside the server | The whole site unreachable, even if Prometheus is down |

All alerts end as email through SNS. SLOs: 99% of `/api` requests without a 5xx, and 95% answered in under 500 ms, measured over a rolling window of up to 3 days, the Prometheus retention (DR-27). Logs are JSON, shipped to CloudWatch, kept 7 days.

**Why monitoring runs in PROD, not in the DEV VM:** monitoring from the laptop would mean opening metrics ports on PROD, alerts would stop whenever the laptop sleeps, and PROD would no longer rebuild as one piece. The PROD stack is kept small instead (3-day retention, memory limits, no Loki), and the outside probe covers "what if monitoring itself is down". DEV runs no monitoring (laptop memory); dashboards and rules are checked on PROD, where Grafana is started only when needed (DR-34).

## 10. Security

| Area | Control |
| --- | --- |
| Network | Only TCP 80 open. No SSH, no public Kubernetes API, no public metrics; administration through AWS Systems Manager. Network policies inside the cluster: default deny, then only the paths the app needs |
| Secrets | Parameter Store (SecureString) → External Secrets → Kubernetes Secrets, encrypted at rest by k3s. Nothing secret in Git, images or Terraform state |
| Identity | One IAM role per job, each with the permissions boundary. Pods get AWS access by role chaining from the node role. Jenkins assumes `role-ci` (push to its ECR repositories, find the PROD server). IMDSv2 required; only the four AWS-using pods may reach the metadata (DR-33) |
| Workloads | Non-root containers, no privilege escalation, all capabilities dropped, read-only root filesystem (all but PostgreSQL and Redis), Pod Security `restricted` |
| Supply chain | Pinned base images and dependencies; Trivy blocks HIGH and CRITICAL findings; ECR scan on push; same digest from DEV to PROD |
| Data | Personal data stays in `members_db`; exports and reports carry `member_id` only |

## 11. What happens when something fails

| Failure | What the platform does | Recovery target |
| --- | --- | --- |
| A service pod dies | Kubernetes restarts it; the second replica keeps serving | < 1 min, no data lost |
| notification-service dies mid-message | The message is not acknowledged; another pod claims it | < 1 min, no message lost |
| membership-service down | Bookings refused with a clear 503; the rest of the app works | Back when the pod restarts |
| PostgreSQL pod restarts | Data is on the EBS volume; services reconnect | < 2 min, no data lost |
| A bad release | Rollout stalls, old pods keep serving; `git revert` rolls back | Minutes, no outage |
| Server reboots or is stopped | k3s, Flux and the apps start by themselves | < 10 min |
| PROD destroyed | `terraform apply`; restore-if-empty brings the data back | < 30 min, data since the last backup |
| Laptop off | PROD keeps running and alerting; only CI and DEV pause | – |

## 12. Key decisions

Each decision has a record in [adr/](adr/README.md) with the options considered, their pros and cons, and why one was chosen. The first fifteen are below; DR-16 to DR-36 were added while building (list in the [Technical Specification](04-technical-specification.md), section 16).

| # | Decision | Main alternative rejected |
| --- | --- | --- |
| DR-1 | FitOps, own code, four services | Open-source app; 3 or 6 services |
| DR-2 | Slim / Alpine images, non-root, no HIGH/CRITICAL findings | Full images; distroless |
| DR-3 | Settings from the environment; no start without `JWT_SECRET` | Default secret in code |
| DR-4 | nginx frontend routes `/api`, addresses set at start | Browser calling each service |
| DR-5 | Local run with Docker Compose | Separate `docker run` commands |
| DR-6 | k3s for DEV and PROD | MicroK8s, kubeadm |
| DR-7 | DEV as a Vagrant VM: `provision.sh` automatic, `setup-dev.sh` by hand | Ansible; k3d |
| DR-8 | Jenkins for CI, Flux for GitOps | Argo CD; `kubectl` from CI |
| DR-9 | Kustomize for FitOps; Helm only for add-ons | Own Helm chart; two YAML copies |
| DR-10 | Traefik ingress on port 80, no AWS load balancer | NodePort; load balancer (not allowed) |
| DR-11 | 2 replicas, autoscaling, 4 GB memory budget | 1 or 3 replicas |
| DR-12 | Redis Streams for messaging | RabbitMQ, Kafka |
| DR-13 | Monitoring inside PROD, plus CloudWatch and a probe | Monitoring in the DEV VM |
| DR-14 | Terraform: two stacks, S3 state, native locking | One stack; DynamoDB locking |
| DR-15 | Public subnet, port 80 only, IP looked up by tag | NAT gateway, Elastic IP (not allowed) |

## 13. Known limits

- One server: a hardware failure means downtime until the EC2 recover action or a rebuild. Accepted for the budget; the rebuild path is tested.
- No HTTPS: no domain or certificate may be bought (A-06).
- The public IP changes at each start (no Elastic IP); `scripts/prod-url.sh` finds the current address by the instance tag.
- PostgreSQL and Redis are single instances; their protection is the daily backup, the nightly restore test and a fast rebuild (6 min 5 s measured), not replication.
- CI and DEV run only while the laptop is on.
