# FitOps — Technical Specification (as built)

| | |
| --- | --- |
| Version | **2.0 · as built, Wed 23 Dec 2026** (Checkpoint 4). Version 1.0 was the design for Checkpoint 1 (Fri 4 Dec); what changed is in section 0. |
| Author | Md. Rashedul Islam (trainee 30251) |
| Related | [Architecture](architecture.md) · [BRD](01-brd.md) · [Project Plan](03-project-plan.md) · [Cost Report](05-cost-report.md) · [Runbook](06-runbook.md) · [Recovery Plan](07-recovery-plan.md) · [Recovery Test Report](08-recovery-test-report.md) · [Security Review](09-security-review.md) · [Decision records](adr/README.md) |

FitOps runs on k3s in two environments built only from code: DEV in a Vagrant VM on my laptop, PROD on one EC2 server in ap-south-1. Jenkins builds, tests and scans each changed service once and pins the image digest in Git; Flux in each cluster pulls the approved version from Git (GitOps), so nothing outside needs the Kubernetes API. One `terraform apply` rebuilds PROD from nothing, including its data: measured 6 min 5 s with 0 rows lost.

## 0. What changed from the design (v1.0)

| Area | Design (v1.0) | As built | Why |
| --- | --- | --- | --- |
| Service hours | Start 09:00, stop 18:30 | Start 07:45 Mon–Fri, stop 19:30 every day | Office hours 08:00–19:00; jobs run until 19:00 (DR-35) |
| Daily jobs | Generator 10–16, export 16:30, backup 17:00, snapshot 17:30 | Generator 09–18 hourly, export 18:30, backup 18:45, restore test 19:00; no snapshot | Longer day of activity; restore test added (DR-32); snapshots denied by the academy policy (DR-30 update) |
| AWS access for pods | One role per workload (`role-secrets`, `role-alerts`, `role-dlm`) | Node role through IMDSv2 (External Secrets, Alertmanager); backup and export switch to `role-backup` / `role-exporter` | `sts:AssumeRole` was denied at first (DR-19); role chaining added later (DR-30, DR-31) |
| ECR pulls | kubelet credential provider | Secret `ecr-pull`, refreshed at boot and every 6 h | Simpler with the academy rules (DR-21) |
| Disk snapshots | DLM, keep 7 | None; snapshot Lambda in code, schedule off | DLM and `ec2:CreateSnapshot` denied (DR-30) |
| Monitoring | Always on, Helm-managed | Prometheus and Alertmanager always on; Grafana only when needed; Helm upgrades paused | A Helm upgrade and a Helm install overloaded the 4 GB server (DR-28, DR-34) |
| DEV monitoring | Same stack as PROD | None (PROD only) | Laptop memory |
| Network policies | Planned | Built: default deny, 16 policies, checked by a script | DR-33 |
| Rollback | Jenkins "Rollback" job | `git revert` of the "Promote … to PROD" commit | Same result, nothing extra to maintain (DR-25) |
| PROD verification | SSM Run Command | Jenkins waits until PROD's public URL answers with the new version | No SSM permission needed in CI |
| Repository | `jobs/`, `infra/terraform/modules/` | `tools/`, `monitoring/`, two flat Terraform stacks | Fewer layers for one server |

## 1. Design principles

| Principle | What it means here |
| --- | --- |
| Everything as code | Terraform for AWS; Vagrant with one install script for DEV (the same k3s + Flux script as PROD); Kustomize for FitOps and Helm releases for add-ons; Jenkins configuration, dashboards, alert rules, network policies and the Databricks job are in Git |
| Git is the source of truth | The clusters run what `main` says. A release or a rollback is a commit (DR-25) |
| Build once, promote by digest | An image is built and scanned once; DEV and PROD run the same digest |
| Rebuild, don't repair | PROD can be destroyed and rebuilt with one command; the data comes back from the newest backup (DR-32) |
| No inbound admin access | No SSH, no public Kubernetes API, no public dashboards. Administration through SSM only; only port 80 is open (DR-18) |
| Least privilege | No stored AWS keys in the cluster; each job reaches only its own bucket and parameters; nothing inside the cluster talks to anything it does not need (DR-33) |
| Fit the budget | One t3a.medium; every workload has memory requests and limits; PROD runs only in working hours (DR-35): about $12.70 a month |

## 2. Architecture overview

![FitOps architecture](architecture.png)

The editable source is [architecture.drawio](architecture.drawio); [architecture-diagram.md](architecture-diagram.md) lists every connection. The reasons are in the [decision records](adr/README.md) DR-1 to DR-36.

## 3. Application

| Component | Language | Port | Data | Talks to |
| --- | --- | --- | --- | --- |
| frontend | React 19, served by nginx-unprivileged | 8080 | – | routes `/api/*` to the four services |
| member-service | Python 3.13 / FastAPI | 8001 | PostgreSQL `members_db` | – |
| membership-service | Python 3.13 / FastAPI | 8002 | PostgreSQL `billing_db` | Redis stream (publish) |
| class-service | Node.js 24 / Express | 8003 | PostgreSQL `classes_db`, Redis cache | membership-service (HTTP), Redis stream (publish) |
| notification-service | Python 3.13 / FastAPI | 8004 | Redis | Redis stream `fitops-events` (consumer group) |

One PostgreSQL server holds three databases, each with its own user (`members_user`, `billing_user`, `classes_user`); `exporter_user` is read-only, with only `id`, `created_at`, `updated_at` of members. Every service exposes `/healthz`, `/readyz`, `/metrics` and `/version`, logs JSON to stdout, reads its settings from the environment, refuses to start without `JWT_SECRET`, and runs as non-root (UID 10001; nginx UID 101).

Jobs: `tools/generator` (realistic gym activity through the public API) and `tools/exporter` (daily export, section 11). The backup and restore test use the official PostgreSQL and AWS CLI images with scripts from Git.

## 4. Environments

| | Local | DEV | PROD |
| --- | --- | --- | --- |
| Where | Docker Desktop | Vagrant VM on the laptop: 4 vCPU, 8 GB, 192.168.56.10 | EC2 t3a.medium: 2 vCPU, 4 GB, gp3 30 GB, 2 GB swap |
| Runs on | Docker Compose | k3s, single node | k3s, single node |
| Built by | `docker compose up` | `vagrant up` | `terraform apply` (first-boot script) |
| Deployed by | Compose | Flux, `clusters/dev` | Flux, `clusters/prod` |
| Images | Built locally | ECR, same digest as PROD | ECR |
| Secrets | `.env` (git-ignored) | Kubernetes Secret from git-ignored `dev/secrets.env` | Parameter Store → External Secrets |
| Replicas | 1 | 1 | 2 per service; class-service 2–4 (HPA) |
| Monitoring | – | – | Prometheus, Alertmanager → SNS; Grafana on demand; CloudWatch; outside probe |
| Address | http://localhost:8080 | http://192.168.56.10 | http://&lt;public IP&gt;, changes at each start (`scripts/prod-url.sh`) |
| Hours | On demand | On demand | Mon–Fri 07:45–19:30 Dhaka, automatic |

## 5. Repository layout

```
fitops/
├── services/                 the four services (code, tests, Dockerfile)
├── frontend/                 React app, Dockerfile, nginx template
├── tools/                    exporter (daily export), generator (activity)
├── deploy/
│   ├── base/                 one folder per workload, configmap, ingress, network policies
│   └── overlays/{dev,prod}/  digests, replicas, HPA, PDBs, CronJobs, External Secrets, PROD-only policies
├── clusters/{dev,prod}/      Flux entry points: namespace, platform, apps, monitoring
├── platform/prod/            External Secrets Operator (Helm release)
├── monitoring/prod/          stack/ (kube-prometheus-stack, paused) and config/ (rules, monitors, dashboards)
├── infra/terraform/          bootstrap/ (kept) and prod/ (destroyable)
├── dev/                      Vagrantfile, provision.sh, setup-dev.sh, versions.env, Jenkins as code
├── ci/ + Jenkinsfile         pipeline steps (tests, scans, push, promote, verify)
├── databricks/               Asset Bundle: job, notebooks, dashboard
├── local/ + compose.yaml     local runs
├── scripts/                  install-k3s-flux, set-secrets, prod-shell, prod-url, prod-ui, wait-prod, netpol-check, …
└── docs/                     BRD, WBS, plan, this spec, cost, runbook, recovery, security, decision records
```

## 6. AWS infrastructure (Terraform)

### 6.1 Two stacks

| Stack | Lifetime | Contents | State |
| --- | --- | --- | --- |
| `bootstrap` | Whole project | S3 state, backup and raw-data buckets; 8 ECR repositories (immutable tags, scan on push, keep 10); SNS topic `sns-alerts`; CI user and `role-ci` | Its own S3 bucket |
| `prod` | Destroy and rebuild freely (46 resources) | VPC, public subnet, internet gateway, route table, security group; EC2 and its disk; node, backup, exporter, scheduler, probe and snapshot roles; schedules; log groups and alarms; probe and snapshot Lambdas | S3 backend, native locking (`use_lockfile`) |

Secret values are never in Terraform or its state: `scripts/set-secrets.sh` writes them to Parameter Store as SecureString.

### 6.2 Tags and names

`default_tags` puts `Owner = trainee-30251`, `Project = fitops`, `Environment = prod`, `CostCenter` and `Name` on every resource; `scripts/check-tags.sh` checks them. Names follow `trainee-30251-fitops-<type>-<role>[-<nn>]`, for example `…-ec2-app-01`, `…-sg-app`, `…-s3-backup`, `…-ecr-class-service`, `…-sns-alerts`. Log groups: `/trainee-30251/fitops/{syslog,cloud-init,containers}`.

### 6.3 Network

| Item | As built |
| --- | --- |
| VPC, subnet | `10.23.0.0/16`, one public subnet `10.23.1.0/24`, public IPv4 on launch; no NAT gateway, Elastic IP or load balancer (DR-15) |
| Security group `sg-app` | Inbound TCP 80 from anywhere only. Outbound all (GitHub, ECR, S3, SSM, Databricks); limiting it to 443/22/80 is on the security review's later list (F3) |
| Not open | 22, 6443, 5432, 6379, 9090, 3000 — reached only through SSM port forwarding (`scripts/prod-ui.sh`) |
| Entry | k3s ServiceLB on port 80 → Traefik ingress → frontend (DR-10) |

### 6.4 Server

| Item | As built |
| --- | --- |
| Instance | t3a.medium (the only allowed type), unlimited CPU credits (DR-20) |
| Image | Ubuntu 24.04 LTS, looked up at apply time |
| Disk | gp3 30 GB, encrypted, deleted with the instance; 2 GB swap file, `swappiness=10` |
| Metadata | IMDSv2 required, hop limit 2; inside the cluster only the four AWS-using pods may reach it (DR-33) |
| Access | SSM Session Manager only, no key pair (DR-18) |
| First boot | `user-data.sh.tftpl`: swap, AWS CLI, Flux key from Parameter Store, `ecr-pull` refresher (systemd timer, every 6 h), then `scripts/install-k3s-flux.sh` with `clusters/prod` |
| Host monitoring | CloudWatch agent (installed with `scripts/install-cw-agent.sh`); alarms on disk, memory and both status checks (recover, reboot) |
| Snapshots | None (academy policy); the daily pg_dump in S3 is the backup (DR-30) |

### 6.5 IAM (checked in the security review, 23 Dec)

| Role | Used by | Allowed |
| --- | --- | --- |
| `…-role-node` | EC2 instance profile; through it External Secrets, Alertmanager, the CloudWatch agent | SSM managed core; ECR pull from own repositories; read `/trainee-30251/fitops/*`; write own log groups; publish to `sns-alerts`; assume `role-backup` and `role-exporter` |
| `…-role-backup` | Backup, restore test, `fetch-backup` | List, read and write `s3-backup` under `postgres/` |
| `…-role-exporter` | Daily export | Write `s3-data-raw`; read the two Databricks parameters |
| `…-role-ci` | Jenkins (through a CI user that may only assume it, DR-23) | Push to the 8 own ECR repositories; find the PROD server |
| `…-role-scheduler` | EventBridge Scheduler | Start and stop my tagged server |
| `…-role-probe`, `…-role-probe-scheduler` | Probe Lambda and its schedule | Find PROD by tag, write probe metrics and logs; invoke the probe |
| `…-role-snapshot`, `…-role-snapshot-scheduler` | Snapshot Lambda (schedule off) | Snapshots of my tagged disk; to be removed (security review F20) |

The node role's old raw-bucket access was removed on 23 Dec (security review F1). Every role carries the academy permissions boundary.

### 6.6 Parameters (SecureString, `/trainee-30251/fitops/…`)

`jwt-secret`, `postgres-password`, `members-db-password`, `billing-db-password`, `classes-db-password`, `exporter-db-password`, `grafana-admin-password`, `databricks-host`, `databricks-token`, `flux-deploy-key`; plus `cloudwatch-agent-config` (settings, written by Terraform). Values come from the git-ignored `~/.fitops/prod-secrets.env`.

## 7. Rebuild without manual steps

```mermaid
sequenceDiagram
  autonumber
  participant Me as terraform apply
  participant AWS
  participant EC2 as EC2 (first boot)
  participant Flux
  participant K8s as k3s
  Me->>AWS: network, roles, server, schedules, alarms, probe
  AWS->>EC2: boot Ubuntu 24.04
  EC2->>EC2: swap, AWS CLI, ecr-pull refresher
  EC2->>AWS: read flux-deploy-key from Parameter Store
  EC2->>K8s: install pinned k3s (secrets encryption on) + Flux → clusters/prod
  Flux->>K8s: platform: External Secrets
  K8s->>AWS: External Secrets read Parameter Store → Secret fitops-secrets
  Flux->>K8s: apps: PostgreSQL, Redis, services, CronJobs, network policies
  K8s->>AWS: fetch-backup (role-backup): newest complete backup from s3-backup
  K8s-->>Me: restore-if-empty, all pods Ready; scripts/wait-prod.sh says PROD READY
```

- Measured on 22 Dec: **6 min 5 s** from `terraform destroy` to PROD READY, **0 rows lost** (Recovery Test Report R2).
- Not part of the rebuild, done afterwards on purpose: the monitoring stack (calm install, runbook 4.12, DR-34), the CloudWatch agent (`install-cw-agent.sh`) and copying `netpol-check.sh` to the server.
- DEV: `vagrant destroy -f && vagrant up` (23 min 26 s on 7 Dec).

## 8. Kubernetes design

### 8.1 Namespaces

| Namespace | Contents | Pod Security |
| --- | --- | --- |
| `fitops-dev` / `fitops-prod` | Services, frontend, PostgreSQL, Redis, CronJobs, exporters | `restricted` (enforced; a non-compliant pod is refused) |
| `monitoring` | Prometheus, Alertmanager, Grafana, operator, node-exporter, kube-state-metrics | `privileged` enforce, `baseline` warn (node-exporter needs host access) |
| `external-secrets` | External Secrets Operator | chart default |
| `flux-system` | Flux | default |

### 8.2 Workloads and memory (PROD)

| Workload | Kind | Replicas | Memory request / limit |
| --- | --- | --- | --- |
| member, membership, notification | Deployment + PDB | 2 each | 96 / 192 Mi |
| class-service | Deployment + HPA (CPU 70 %) + PDB | 2–4 | 96 / 192 Mi |
| frontend | Deployment + PDB | 2 | 16 / 64 Mi |
| PostgreSQL 17 | StatefulSet, PVC 5 Gi, init container `fetch-backup` | 1 | 128 / 384 Mi |
| Redis 8 | StatefulSet, PVC 1 Gi, append-only file | 1 | 32 / 96 Mi |
| postgres-exporter, redis-exporter | Deployment | 1 each | small |
| Prometheus | Operator-managed, 3 days or 3 GB | 1 | 384 Mi / 1 Gi |
| Alertmanager, operator, kube-state-metrics, node-exporter | Helm (paused) | 1 each | about 100 Mi together |
| Grafana | Helm (paused) | **0**, 1 when needed | about 350 Mi in use |
| generator, export, backup, restore test | CronJob | – | short runs |

Measured on 23 Dec: about 1,400 MB available with the app alone, about 1,000 MB with monitoring (without Grafana), about 635 MB with Grafana (then swap is used). Hence Grafana on demand (DR-34).

### 8.3 Configuration, health and safety

- **Config and secrets:** ConfigMap `fitops-config`; Secret `fitops-secrets` from Parameter Store (External Secrets, DR-17); k3s encrypts Secrets at rest.
- **Probes:** liveness `/healthz`, readiness `/readyz`.
- **Security context:** non-root, numeric UID, no privilege escalation, all capabilities dropped, `seccompProfile: RuntimeDefault`; read-only root filesystem for every container except PostgreSQL and Redis (security review F7, later).
- **Availability:** 2 replicas and a PDB (`minAvailable: 1`) per stateless service; rolling updates without downtime. No `preStop` pause yet: one request in 205 failed while a pod stopped (Test Report F4).
- **Network policies (DR-33):** default deny in the app namespace; each component may reach only what it needs (runbook 4.19); only PostgreSQL's `fetch-backup`, the backup, the restore test and the export may reach the metadata and HTTPS. `scripts/netpol-check.sh`: 14 of 14 results as expected on DEV and PROD.

### 8.4 Images

Tag = short commit SHA; the overlays pin the **digest**, so DEV and PROD run the proven same build. ECR: immutable tags, scan on push, last 10 images kept. Bases: `python:3.13-slim`, `node:24-alpine`, `nginxinc/nginx-unprivileged:stable-alpine`.

## 9. Release pipeline (Jenkins + Flux, DR-25)

```mermaid
sequenceDiagram
  autonumber
  participant Dev as Me
  participant GH as GitHub
  participant J as Jenkins (DEV VM)
  participant ECR
  participant FD as Flux · DEV
  participant FP as Flux · PROD
  Dev->>GH: merge PR into main (refs #task)
  J->>GH: scan every 5 min, see the change
  J->>J: changed services, secret scan, unit tests, build, Trivy gate
  J->>ECR: push :<sha> (role-ci), read digest
  J->>GH: commit "Promote <sha> to DEV" (dev overlay)
  FD->>GH: pull, roll out to fitops-dev
  J->>J: verify DEV pods and /api/version
  J->>Dev: approval (30 min)
  Dev->>J: Promote to PROD
  J->>GH: commit "Promote <sha> to PROD … approved by admin"
  FP->>GH: pull, rolling update in fitops-prod
  J->>J: wait until PROD's public URL answers with the new version
```

| Stage | As built |
| --- | --- |
| Trigger | Multibranch scan every 5 min (Jenkins is not reachable from the internet, so no webhook); its own "Promote" commits (author FitOps CI) build nothing, so the pipeline never triggers itself |
| Checks | Trivy secret scan; unit tests (`pytest`, `node --test`); Trivy image gate: HIGH or CRITICAL with a fix fails the build (DR-24) |
| Deploy | Digests committed to the overlays; Flux applies them (DEV at once, PROD after approval) |
| Rollback | `git revert` of the "Promote … to PROD" commit; Flux rolls back with the same rolling update; old images stay in ECR |

## 10. Observability

| Part | As built |
| --- | --- |
| Metrics | Prometheus scrapes the 4 services, PostgreSQL and Redis exporters, Traefik, kubelet, API server, CoreDNS, kube-state-metrics, node-exporter: 23 targets, every 30 s, kept 3 days or 3 GB |
| Dashboards | Grafana folder FitOps: Services, SLO, Cluster, PostgreSQL, Redis (JSON in Git). Grafana runs only when needed (DR-34) |
| SLO (DR-27) | 99 % of API requests without 5xx; p95 under 500 ms (sign-up and login left out); rolling window up to 3 days |
| Alerts (12 rules) | ServiceUnavailable, PostgresDown, RedisDown, ErrorBudgetFastBurn, NodeMemoryCritical (critical); ErrorBudgetSlowBurn, LatencyHigh, NodeMemoryLow, RedisMemoryHigh, NotificationConsumerDown, EventsNotPublished, MetricsDown (warning). Alertmanager → SNS → e-mail. Last tested 23 Dec (FIRING 14:40, RESOLVED 14:46) |
| Outside the server | CloudWatch alarms: disk > 80 %, memory > 90 %, system status (recover), instance status (reboot), probe down 10 min. Probe Lambda every 5 min, 08:00–19:25 working days |
| Logs | CloudWatch agent: `/trainee-30251/fitops/{syslog,cloud-init,containers}`, 7 days |

## 11. Business data flow (DR-31)

| Part | As built |
| --- | --- |
| Generator | Hourly 09:00–18:00 working days: 2–6 sign-ups per run, plans bought, classes booked, through the real API |
| Export | 18:30, `role-exporter`, read-only `exporter_user`; rows changed since the watermark (5-min overlap); JSON Lines + `_manifest.json` to `s3-data-raw/<table>/date=YYYY-MM-DD/` and the Databricks volume; then starts `fitops-daily` |
| Databricks job | Asset Bundle in `databricks/`: bronze → data checks → silver (`MERGE`) → gold (`daily_kpis`, `revenue_by_plan`, `class_utilisation`); a failed check stops the day before silver; failure e-mail |
| Report | Dashboard "FitOps daily report" on `workspace.fitops_gold` |
| Re-run, backfill, rebuild | Same `run_date` gives the same result; silver and gold can be rebuilt from raw (runbook 4.17) |

## 12. Backup and recovery

| Item | As built |
| --- | --- |
| Backup | 18:45: `pg_dump -Fc` of the 3 databases + users (no passwords) + `SHA256SUMS` → `s3-backup/postgres/<date>/`; kept 14 days. The dump waits for PostgreSQL first (network policies, DR-33) |
| Restore test | 19:00: newest backup into scratch databases, row counts compared with live, `problems=0` expected (DR-32) |
| Restore-if-empty | PostgreSQL on an empty disk restores the newest backup before it accepts connections |
| Redis | Append-only file on its PVC; cache and in-flight events only, not backed up |

Measured on 22 Dec (Recovery Test Report):

| Failure | RTO target | Measured | RPO measured |
| --- | --- | --- | --- |
| All pods of one service | < 1 min | 5 s down | 0 |
| PostgreSQL pod / Redis pod | < 2 min / < 1 min | 14 s each, no outage seen | 0 rows |
| Server reboot | < 10 min | ≤ 2 min 45 s | 0 rows |
| Full rebuild | < 30 min | 6 min 5 s | 0 rows (since the last backup by design) |

## 13. Security controls (Security Review, 23 Dec)

| Area | As built |
| --- | --- |
| Secrets | Parameter Store → External Secrets → Secrets; k3s encryption at rest; nothing secret in Git: 0 findings in the committed files and the whole history (Trivy) |
| Supply chain | Pinned bases; Trivy secret scan and image gate in Jenkins; ECR scan on push; immutable tags; non-root images |
| Cluster | Pod Security `restricted`; network policies, default deny (DR-33); metadata only for the four AWS-using pods |
| Network | Only TCP 80 open; admin through SSM; IMDSv2 required |
| Identity | No AWS keys in the cluster; one role per job through the node role; CI user can only assume `role-ci` |
| Config scan | `trivy config` on Terraform, Dockerfiles and PROD manifests: every finding decided (accepted with reason, false positive or later); nothing urgent |
| Data privacy | Personal data stays in `members_db`; exports carry `member_id` and dates only |

## 14. Cost (Cost Report, 23 Dec)

| | |
| --- | --- |
| Measured 1–22 Dec | $3.47 tagged + about $0.39 public IPv4 = about $3.86 |
| Unit prices | t3a.medium $0.0246/h; gp3 $0.0912/GB-month; IPv4 $0.005/h; CPU credits $0.05/vCPU-h |
| Per month | about $12.70 with the schedule, about $24.40 if 24/7 (saving 48%) |
| Project to handover | about $6.60; Databricks Free Edition, DEV and Jenkins $0 |

## 15. Daily schedule (Asia/Dhaka)

| Time | What happens |
| --- | --- |
| 07:45 (Mon–Fri) | Scheduler starts the server; FitOps is back in 2–4 min on a new IP |
| 08:00–19:25 | Outside probe every 5 min |
| 09:00–18:00 | Generator every hour |
| 18:30 | Export → S3 raw → Databricks volume → `fitops-daily` |
| 18:45 | Backup to S3 |
| 19:00 | Restore test |
| 19:30 (every day) | Scheduler stops the server |

Holidays: `terraform apply -var holiday=true` the evening before (runbook 4.7).

## 16. Decision records

36 records in [adr/README.md](adr/README.md), each with problem, options (pros and cons), decision, why and consequences. Recorded since version 1.0 of this spec:

| DR | Decision |
| --- | --- |
| DR-16 | DEV images built inside the VM (replaced by DR-25) |
| DR-17 | PROD secrets in Parameter Store, synced by External Secrets |
| DR-18 | Admin access through SSM Session Manager |
| DR-19 | AWS access for pods through the node role (IMDSv2) |
| DR-20 | Unlimited CPU credits |
| DR-21 | ECR login with a refreshed pull Secret |
| DR-22 | Rebuild without the database (replaced by DR-32) |
| DR-23 | Jenkins reaches AWS through a CI user that can only assume `role-ci` |
| DR-24 | Trivy gate |
| DR-25 | Releases by digest through Git, DEV then PROD after approval |
| DR-26 | Monitoring on the PROD server, UIs only through SSM |
| DR-27 | SLO and alerts |
| DR-28 | Pause Helm upgrades of monitoring |
| DR-29 | CI tool: Jenkins |
| DR-30 | Backups: pg_dump to S3 (snapshot off) |
| DR-31 | Daily report pipeline |
| DR-32 | Restore-if-empty |
| DR-33 | Network policies |
| DR-34 | Monitoring back on PROD, Grafana only when needed |
| DR-35 | Start/stop schedule |
| DR-36 | Repository standards |

## 17. Known limitations

| Item | Impact | Plan |
| --- | --- | --- |
| Single 4 GB server | A server failure is downtime until recovery (measured ≤ 2 min 45 s reboot, 6 min rebuild); little memory headroom | Grafana on demand; monitoring never installed together with a rebuild (DR-34) |
| HTTP only, no domain | Traffic is not encrypted | Domain and certificate (security review later list) |
| Address changes every morning | Bookmarks break | `scripts/prod-url.sh`; no Elastic IP allowed |
| Monitoring chart paused | Chart changes in Git do not reach PROD; a rebuild needs a calm manual install | DR-28, DR-34, runbook 4.12 |
| No disk snapshots | Only the daily dumps protect the data | Accepted (academy policy); restore tested every evening |
| One failed request while a pod stops | Rare error during a rollout | `preStop` pause (Test Report F4) |
| Up to one working day of data lost if the server is lost unplanned | RPO ≤ 1 working day | Accepted in the BRD |
| Outbound traffic not limited at the security group | Wider than needed | Ports 443, 22, 80 only (security review F3) |
| frontend restarts a few times at each start | nginx exits while the services are not yet resolvable; harmless, Ready within minutes (runbook 4.14) | Resolve upstreams at request time in the nginx template |
