# FitOps — Technical Specification v1

| | |
| --- | --- |
| Version | 1.0 · design, for Checkpoint 1 (Fri 4 Dec 2026). The final version, as built, is due at Checkpoint 4 (Thu 24 Dec). |
| Author | Md. Rashedul Islam |
| Related | [Architecture](architecture.md) · [BRD](01-brd.md) · [Project Plan](03-project-plan.md) · [WBS](wbs.xlsx) · [Runbook](06-runbook.md) · [Assumptions](assumptions.md) |

FitOps runs on k3s in two environments built only from code: DEV in a Vagrant VM on my laptop, PROD on one EC2 instance. Jenkins builds, tests and scans each changed service once; Flux pulls the approved version from Git into each cluster (GitOps), so nothing outside ever needs access to the Kubernetes API. One `terraform apply` rebuilds PROD from nothing, including restoring its data, with no manual step.

## 1. Design principles

| Principle | What it means here |
| --- | --- |
| Everything as code | Terraform for AWS; Vagrant with a shell provisioner for the DEV VM (same k3s + Flux script as PROD); Kustomize and Helm releases for Kubernetes; Jenkins configuration, Grafana dashboards, alert rules and the Databricks job all live in Git |
| Git is the source of truth (GitOps) | The cluster runs what Git says. Flux in each cluster pulls changes; a release or rollback is a commit |
| Build once, promote by digest | An image is built and scanned once; DEV and PROD run the same image digest |
| Rebuild, don't repair | PROD can be destroyed and recreated with one command; data comes back from the latest backup automatically |
| No inbound admin access | No SSH, no public Kubernetes API, no public metrics. Administration goes through AWS Systems Manager; only port 80 is open to the internet |
| Least privilege | Each job assumes its own IAM role; every role carries the permissions boundary |
| Push, don't pull, for data | PROD sends each day's data to S3 and Databricks; Databricks never reads AWS |
| Fit the budget | One `t3a.medium`; every workload has memory requests and limits; PROD sleeps outside working hours |

## 2. Architecture overview

![FitOps architecture](architecture.png)

The editable source is [architecture.drawio](architecture.drawio); [architecture-diagram.md](architecture-diagram.md) shows every connection. The reasons behind each part are in the decision records, [DR-1 to DR-15](adr/README.md).

## 3. Application

Unchanged from the [README](../README.md); summarised here because the platform is built around it.

| Component | Language | Port | Data | Talks to |
| --- | --- | --- | --- | --- |
| frontend | React 19, served by nginx-unprivileged | 8080 | – | routes `/api/*` to the four services |
| member-service | Python 3.13 / FastAPI | 8001 | PostgreSQL `members_db` | – |
| membership-service | Python 3.13 / FastAPI | 8002 | PostgreSQL `billing_db` | Redis stream (publish) |
| class-service | Node.js 24 / Express | 8003 | PostgreSQL `classes_db`, Redis cache | membership-service `/internal` (HTTP), Redis stream (publish) |
| notification-service | Python 3.13 / FastAPI | 8004 | Redis | Redis stream (consumer group) |

Every service exposes `/healthz`, `/readyz`, `/metrics` and `/version`, logs JSON to stdout, reads all settings from environment variables, refuses to start without `JWT_SECRET`, and shuts down cleanly on SIGTERM. All images run as non-root: UID 10001 for the four services, UID 101 (nginx) for the frontend.

## 4. Environments

| | Local | DEV | PROD |
| --- | --- | --- | --- |
| Purpose | Developer run, Checkpoint 1 | Test copy; every change lands here first | Live system for members |
| Where | Docker Desktop on the laptop | Vagrant VM on the laptop: 4 vCPU, 8 GB | EC2 `t3a.medium`: 2 vCPU, 4 GB, gp3 30 GB |
| Runs on | Docker Compose | k3s, single node | k3s, single node |
| Built by | `docker compose up` | `vagrant up` (shell provisioner) | `terraform apply` (cloud-init) |
| Deployed by | Compose | Flux, `deploy/overlays/dev` | Flux, `deploy/overlays/prod` |
| Images | Built locally | From ECR, same digest as PROD | From ECR through the instance role |
| Secrets | `.env` files (local-only values) | Kubernetes Secrets from a git-ignored file on the laptop | Parameter Store → External Secrets |
| Replicas | 1 | 1 | 2 for stateless services |
| Monitoring | – | Same stack as PROD, alerts shown in Grafana | Prometheus, Alertmanager → SNS email, Grafana, CloudWatch, external probe |
| Entry point | http://localhost:8080 | http://192.168.56.10 | http://&lt;public IP&gt; (changes at each start; see 6.3) |
| Hours | On demand | On demand | Mon–Fri 09:00–18:30 Dhaka, automatic |

## 5. Repository layout

```
fitops/
├── services/                 the four services (code, tests, Dockerfile, metrics.json)
├── frontend/                 React app, Dockerfile, nginx template
├── jobs/
│   ├── exporter/             daily export to S3 and Databricks (Python)
│   ├── backup/               pg_dump to S3, restore-if-empty (shell + AWS CLI)
│   └── generator/            realistic daily gym activity through the public API
├── deploy/                   Kubernetes, read by Flux (GitOps)
│   ├── base/                 one folder per workload, plus postgres, redis, ingress, network policies
│   └── overlays/{dev,prod}/  replicas, resources, image digests, schedules, environment settings
├── platform/                 cluster add-ons as Flux HelmReleases: monitoring, external-secrets
├── clusters/{dev,prod}/      Flux entry points: what each cluster syncs, in which order
├── infra/terraform/
│   ├── bootstrap/            lives for the whole engagement: state bucket, ECR, data buckets, SNS
│   ├── prod/                 destroyable: network, EC2, IAM, scheduler, alarms, probe
│   └── modules/              network, compute, iam
├── dev/                      Vagrantfile, provision.sh (automatic), setup-dev.sh (by hand), versions.env, secrets.env.example
├── ci/                       Jenkins configuration as code
├── Jenkinsfile
├── databricks/               Databricks Asset Bundle: job, notebooks, dashboard
├── local/                    Docker Compose for the local run
├── scripts/                  install-k3s-flux.sh (DEV and PROD), set-secrets, prod-url, ssm-tunnel helpers
└── docs/                     BRD, plan, WBS, this spec, runbook, decision records
```

## 6. AWS infrastructure (Terraform)

### 6.1 Two stacks

PROD must be destroyable and rebuildable at any time without losing images, backups or raw data. The resources that must survive a rebuild therefore live in a separate stack.

| Stack | Lifetime | Contents | State |
| --- | --- | --- | --- |
| `bootstrap` | Whole engagement; destroyed only at handover | S3 state bucket; ECR repositories; S3 backup and raw-data buckets; SNS alert topic and email subscriptions; CI role | Created with local state, then migrated into its own bucket |
| `prod` | Destroy and rebuild freely | VPC, subnet, internet gateway, route table, security group; EC2 and its disk; instance and workload roles; Scheduler; CloudWatch log groups and alarms; DLM snapshot policy; probe Lambda | S3 backend with native S3 locking (`use_lockfile = true`, Terraform 1.10 or later), no DynamoDB table |

Secret values are never in Terraform or its state. `scripts/set-secrets.sh` writes them to Parameter Store once as SecureString; Terraform only grants roles access to the `/trainee-<id>/fitops/*` path.

### 6.2 Tags and names

The provider's `default_tags` puts the five required tags on every resource: `Owner = trainee-<id>`, `Project = fitops`, `Environment = prod`, `CostCenter = bjit-academy-ysd6-devops-cloud-final-project`, and `Name` set per resource. Every name follows `trainee-<id>-fitops-<type>-<role>[-<nn>]`.

| Resource | Name |
| --- | --- |
| State, backup, raw-data buckets | `trainee-<id>-fitops-s3-iac-state`, `…-s3-backup`, `…-s3-data-raw` |
| ECR repositories | `trainee-<id>-fitops-ecr-member-service`, `…-membership-service`, `…-class-service`, `…-notification-service`, `…-frontend`, `…-exporter`, `…-backup`, `…-generator` |
| Network | `…-vpc-main`, `…-subnet-public-a`, `…-igw-main`, `…-rt-public`, `…-sg-app` |
| Server and disk | `…-ec2-app-01`, `…-ebs-root-01` |
| SNS topic | `…-sns-alerts` |
| Log groups | `/trainee-<id>/fitops/containers`, `/trainee-<id>/fitops/host` |
| Parameters | `/trainee-<id>/fitops/<name>` (table in 6.6) |

### 6.3 Network

| Item | Design |
| --- | --- |
| VPC | My assigned network range (`var.vpc_cidr`); DNS hostnames on |
| Subnet | One public subnet in one Availability Zone; public IPv4 on launch |
| Routing | Route table with `0.0.0.0/0` → internet gateway. No NAT gateway, Elastic IP or load balancer (not allowed) |
| Security group `sg-app` | **Inbound:** TCP 80 from `0.0.0.0/0` only. **Outbound:** all (GitHub, ECR, S3, SSM, Databricks, OS updates) |
| Not open | 22 (SSH), 6443 (Kubernetes API), 5432, 6379, 9090, 3000 — reached only through SSM port forwarding |

Because there is no Elastic IP, the public address changes at every start, so nothing depends on it (DR-15). Right after `terraform apply` it is printed by `terraform output prod_url`; at any other time `scripts/prod-url.sh` finds the running instance by its `Name` tag and prints the URL. The probe Lambda also finds the instance by tag. Traffic enters through k3s ServiceLB on port 80 to the Traefik ingress; there is no AWS load balancer (DR-10).

### 6.4 Server

| Item | Value |
| --- | --- |
| Instance | `t3a.medium` (2 vCPU, 4 GB), one, in the public subnet |
| Image | Latest Ubuntu 24.04 LTS, looked up from Canonical's public SSM parameter at apply time |
| Disk | gp3, 30 GB, encrypted, deleted with the instance |
| Metadata | IMDSv2 required; hop limit 2 so pods can reach it; blocked by network policy for workloads that must not |
| Access | Systems Manager only (SSM agent is in the Ubuntu image); no key pair |
| Monitoring | CloudWatch agent for memory, disk and log files; detailed monitoring off |
| Recovery | CloudWatch alarm on `StatusCheckFailed_System` with the EC2 recover action |
| Snapshots | DLM policy: daily EBS snapshot, keep 7 |

### 6.5 IAM

Every role has the five tags and the boundary `BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY`. Pods on the node cannot get their own AWS identity (k3s has no IRSA), so workloads use **role chaining**: the node role may only assume the named workload roles, and each workload assumes its own.

| Role | Used by | Allowed |
| --- | --- | --- |
| `…-role-node` | EC2 instance profile | SSM managed core; CloudWatch agent; ECR pull from `trainee-<id>-fitops-ecr-*`; `sts:AssumeRole` on the workload roles below |
| `…-role-secrets` | External Secrets | Read `/trainee-<id>/fitops/*` parameters |
| `…-role-exporter` | Export job | Write to `s3-data-raw`; read the Databricks token parameter. Nothing else, as the data guideline requires |
| `…-role-backup` | Backup and restore jobs | Read and write `s3-backup` |
| `…-role-alerts` | Alertmanager | Publish to `sns-alerts` |
| `…-role-ci` | Jenkins (DEV VM) | ECR push and pull; `ssm:SendCommand` on the PROD instance, for verification only |
| `…-role-scheduler` | EventBridge Scheduler | `ec2:StartInstances`, `ec2:StopInstances` on the tagged instance |
| `…-role-probe` | Probe Lambda | Describe instances (find PROD by tag); put CloudWatch metrics |
| `…-role-dlm` | DLM | Create and delete snapshots of tagged volumes |

Jenkins on my laptop cannot use an instance role. It holds my own access key in its credential store and uses it only to assume `role-ci`, so the pipeline itself runs with ECR and SSM rights only.

### 6.6 Parameters (SecureString)

| Parameter | Used by |
| --- | --- |
| `jwt-secret` | all four services |
| `postgres-admin-password`, `members-db-password`, `billing-db-password`, `classes-db-password`, `readonly-db-password` | PostgreSQL init, services, export job |
| `grafana-admin-password` | Grafana |
| `flux-deploy-key` | Flux, read-only GitHub deploy key |
| `databricks-host`, `databricks-token` | Export job |
| `alert-email` | SNS subscription |

## 7. Rebuild without manual steps

```mermaid
sequenceDiagram
  autonumber
  participant Me as terraform apply
  participant AWS
  participant EC2 as EC2 (cloud-init)
  participant Flux
  participant K8s as k3s
  Me->>AWS: network, roles, instance, scheduler, alarms
  AWS->>EC2: boot Ubuntu 24.04
  EC2->>EC2: install pinned k3s + ECR credential provider, CloudWatch agent
  EC2->>AWS: read flux-deploy-key from Parameter Store
  EC2->>K8s: install Flux, create GitRepository → clusters/prod
  Flux->>K8s: platform: External Secrets, monitoring
  K8s->>AWS: External Secrets read Parameter Store → Kubernetes Secrets
  Flux->>K8s: apps: PostgreSQL, Redis, FitOps services, CronJobs
  K8s->>AWS: restore-if-empty (postgres init container): newest dumps from s3-backup
  K8s-->>Me: all pods Ready, terraform output prod_url gives the new URL
```

- **cloud-init** (`infra/terraform/prod/templates/cloud-init.yaml`) is the only thing that runs on the host. It calls `scripts/install-k3s-flux.sh`, the same script the DEV VM uses; the script is idempotent and pins every version.
- **k3s** starts with secrets encryption at rest, the kubelet image credential provider for ECR (pulls through the instance role, no stored tokens), and Traefik on port 80.
- **Restore-if-empty** (DR-32): when PostgreSQL starts on an empty volume, its init container `fetch-backup` downloads the newest complete backup from S3 and its first-start script restores each database before PostgreSQL accepts connections. A fresh install with no backup starts empty. This is what makes "destroy, apply, same data" possible.
- **Target:** working app with data within 30 minutes of `terraform apply`. Measured in the recovery drills.

The DEV VM follows the same idea: `vagrant destroy -f && vagrant up` rebuilds it, and Flux brings everything else from Git.

The DEV VM is built by two scripts that share the same steps (DR-7):

| Script | How it runs | Purpose |
| --- | --- | --- |
| `dev/provision.sh` | **Automatically** by `vagrant up` (Vagrant shell provisioner) | Calls `setup-dev.sh` with every step, non-interactive, logging to `/var/log/fitops-setup.log` |
| `dev/setup-dev.sh` | **By hand** inside a fresh VM: `vagrant ssh`, then `sudo bash /vagrant/dev/setup-dev.sh` | The real installer. Safe to run again; `--step NAME` repeats one step, `--check` shows what is installed and what is missing |
| `scripts/install-k3s-flux.sh` | Called by `setup-dev.sh` in DEV and by cloud-init in PROD | One k3s + Flux installer for both environments |

`setup-dev.sh` steps, each checked before it acts: base packages → Docker → kubectl, kustomize, helm, flux CLI → k3s (through `install-k3s-flux.sh`) → DEV secrets from the git-ignored `dev/secrets.env` → Flux bootstrap (`clusters/dev`) → Jenkins with Configuration as Code. Versions are pinned in `dev/versions.env`. If automatic provisioning stops half-way (network, mirror, timeout), the same script finishes or repairs it by hand, so the result is identical either way.


## 8. Kubernetes design

### 8.1 Namespaces

| Namespace | Contents | Pod Security |
| --- | --- | --- |
| `fitops-dev` / `fitops-prod` | FitOps services, frontend, PostgreSQL, Redis, CronJobs | `restricted` |
| `monitoring` | Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics | `baseline` (node-exporter needs host access) |
| `external-secrets` | External Secrets Operator (PROD only) | `restricted` |
| `flux-system` | Flux controllers | default |

### 8.2 Workloads and memory budget (PROD)

Single node, 4 GB, so every container has requests and limits. Requests total about 1.4 GiB. Estimated real use with ~30 pods is about 2.7 GB normally and 3.6 GB at peak, of about 3.7 GB usable (DR-11); the kubelet reserves memory for the system and a 2 GB swap file is a safety net. Measured on Day 8.

| Workload | Kind | Replicas | Memory request / limit | Notes |
| --- | --- | --- | --- | --- |
| member, membership, notification | Deployment | 2 each | 96 / 192 Mi | Rolling update `maxUnavailable: 0`, `maxSurge: 1` |
| class-service | Deployment + HPA | 2–3 | 96 / 192 Mi | HPA on CPU 70%, to show scaling |
| frontend | Deployment | 2 | 16 / 64 Mi | Ingress `/` → frontend; nginx routes `/api` |
| PostgreSQL 17 | StatefulSet | 1 | 128 / 384 Mi | PVC 5 Gi (local-path on EBS); init creates the three databases and users |
| Redis 8 | StatefulSet | 1 | 32 / 96 Mi | PVC 1 Gi; append-only file on |
| Prometheus | HelmRelease | 1 | 256 / 512 Mi | 3-day retention |
| Alertmanager, Grafana, node-exporter, kube-state-metrics | HelmRelease | 1 each | 176 Mi together | Dashboards and rules from Git |
| External Secrets | HelmRelease | 1 | 64 / 128 Mi | |
| Flux (source, kustomize, helm controllers) | | 1 each | about 200 Mi | |
| generator, exporter, backup | CronJob | – | 64–128 / 128–256 Mi | Short runs at different times |

DEV uses the same manifests with one replica each and no HPA.

### 8.3 Configuration, health and safety

- **Config:** ConfigMaps for settings; Secrets for credentials (External Secrets in PROD, a git-ignored file in DEV). Nothing secret in Git.
- **Probes:** liveness `/healthz`, readiness `/readyz`, on every service.
- **Security context:** `runAsNonRoot`, numeric UID, `allowPrivilegeEscalation: false`, all capabilities dropped, `seccompProfile: RuntimeDefault`, read-only root filesystem with an `emptyDir` for `/tmp`.
- **Availability:** PodDisruptionBudget `minAvailable: 1` for each stateless service; graceful shutdown with `preStop` sleep so in-flight requests finish.
- **Network policies** (enforced by k3s): default deny ingress in the app namespace, then allow only frontend ← ingress; services ← frontend; membership `/internal` ← class-service; PostgreSQL ← the three DB services, exporter, backup; Redis ← membership, class, notification; metrics ← Prometheus. Egress to the metadata address `169.254.169.254` is allowed only for External Secrets, Alertmanager, exporter and backup.

### 8.4 Images

- Tag = short commit SHA; overlays reference the **digest**, so DEV and PROD are provably the same build.
- Bases: `python:3.13-slim`, `node:24-alpine`, `nginxinc/nginx-unprivileged:stable-alpine`; OS packages upgraded at build; production dependencies only.
- ECR lifecycle policy keeps the last 15 images per repository; scan on push on.

## 9. Release pipeline (CI + GitOps)

```mermaid
sequenceDiagram
  autonumber
  participant Dev as Me
  participant GH as GitHub
  participant J as Jenkins (DEV VM)
  participant ECR
  participant FD as Flux · DEV
  participant FP as Flux · PROD
  Dev->>GH: merge PR into main (refs #ticket)
  J->>GH: poll every 2 min, see the change
  J->>J: find changed service(s), run unit tests
  J->>J: build image, Trivy scan (fail on HIGH/CRITICAL with a fix)
  J->>ECR: push :<sha>, read digest
  J->>GH: commit digest to deploy/overlays/dev
  FD->>GH: pull, roll out to fitops-dev
  J->>J: verify DEV: rollout status, readiness, smoke test
  J->>Dev: approval request (input step)
  Dev->>J: approve
  J->>GH: commit same digest to deploy/overlays/prod
  FP->>GH: pull, rolling update in fitops-prod
  J->>FP: verify via SSM Run Command: rollout status, digest, /readyz
```

| Stage | Detail |
| --- | --- |
| Trigger | Jenkins polls `main` (Jenkins is not reachable from the internet, so no webhook). Commits that only touch `deploy/` are skipped, so the pipeline never triggers itself |
| Change detection | `git diff` against the last successful build; only changed services are built |
| Tests | `pytest` or `node --test` for each changed service |
| Build | `docker buildx build`, with `APP_VERSION=<sha>` |
| Security checks | Trivy image scan (HIGH and CRITICAL with a fix fail the build); Trivy filesystem scan for secrets; Trivy config scan of Terraform and manifests |
| Push | ECR, as `role-ci` |
| Deploy DEV | Commit the new digest to the dev overlay, with the ticket reference from the triggering commit |
| Verify DEV | `kubectl rollout status`, `/readyz`, an end-to-end smoke test (sign up, buy, book) |
| Approval | Jenkins `input` step; only I can approve |
| Deploy PROD | Commit the same digest to the prod overlay; Flux applies it |
| Verify PROD | `aws ssm send-command` runs `kubectl rollout status` and checks the running digest on the instance. No Kubernetes API is exposed |
| Rollback | Jenkins "Rollback" job reverts the last prod overlay commit; Flux rolls back with the same zero-downtime rolling update |

## 10. Observability

### 10.1 Metrics and dashboards

Prometheus scrapes every service's `/metrics` (see each `services/*/metrics.json`), node-exporter, kube-state-metrics and Traefik. Grafana dashboards are JSON in Git, loaded by provisioning:

- **FitOps overview:** request rate, error rate and p95 latency per service; SLO and error budget.
- **Business live view:** sign-ups, payments, bookings, check-ins, notifications.
- **Platform:** node CPU, memory and disk; pod restarts; PostgreSQL and Redis up.

### 10.2 Service level

| SLI | SLO | Window |
| --- | --- | --- |
| Availability: share of `/api` requests not answered with 5xx | 99% | 7 days, service hours |
| Latency: share of `/api` requests answered in under 500 ms | 95% | 7 days, service hours |

### 10.3 Alerts

| Alert | Condition | Sent through |
| --- | --- | --- |
| ServiceDown | a service target down for 2 minutes | Alertmanager → SNS email |
| HighErrorRate | 5xx above 5% for 5 minutes | Alertmanager → SNS |
| SlowResponses | p95 above 500 ms for 10 minutes | Alertmanager → SNS |
| PodCrashLooping | more than 3 restarts in 10 minutes | Alertmanager → SNS |
| NotificationWorkerDown | `fitops_notification_consumer_up == 0` for 2 minutes | Alertmanager → SNS |
| EventsLost | `fitops_events_publish_failed_total` increased | Alertmanager → SNS |
| BackupOrExportFailed | the backup or export CronJob failed | Alertmanager → SNS |
| DiskOrMemoryHigh | node disk above 80% or memory above 90% | CloudWatch alarm → SNS |
| InstanceUnhealthy | EC2 system status check failed | CloudWatch alarm → recover + SNS |
| SiteUnreachable | external probe fails twice in a row | CloudWatch alarm → SNS |

The external probe Lambda runs every 5 minutes during service hours, outside the cluster, so it still alerts when the whole server is down.

### 10.4 Logs

The CloudWatch agent ships container logs (JSON) and host logs to `/trainee-<id>/fitops/containers` and `/trainee-<id>/fitops/host`, with 7-day retention.

## 11. Business data flow (must-have 8)

```mermaid
flowchart LR
  gen["generator CronJob<br/>hourly 10:00–16:00"] -->|API calls| app["FitOps services"]
  app --> pg[("PostgreSQL")]
  pg -->|"16:30 export CronJob<br/>rows changed since last export"| raw[("S3 data-raw<br/>&lt;table&gt;/date=YYYY-MM-DD/")]
  pg --> vol["Databricks volume<br/>same files"]
  vol -->|"run-now(run_date)"| job["fitops-daily job"]
  job --> bronze["bronze"] --> silver["silver<br/>MERGE, no personal data"] --> checks{"data checks"}
  checks -->|pass| gold["gold KPIs"] --> dash["AI/BI dashboard"]
  checks -->|fail| mail["failure email"]
```

| Part | Design |
| --- | --- |
| Generator | Signs up members, buys plans, books, cancels and checks in through the public API, so data flows through the real services |
| Export | Python job as `role-exporter`. Reads with a read-only DB user. Exports rows whose `updated_at` is after the last successful export (watermark in S3), so nothing is missed between export and shutdown. Members are exported as `member_id` and `created_at` only. Writes JSON Lines plus a `_manifest.json` with row counts and payment totals. Uploads the same files to the Unity Catalog volume with the Files API, then starts the Databricks job with `run_date` |
| Raw layout | `s3://trainee-<id>-fitops-s3-data-raw/{bookings,payments,subscriptions,sessions,members}/date=YYYY-MM-DD/`; versioning on; never edited or deleted |
| Databricks job | Defined in a Databricks Asset Bundle in `databricks/`, deployed with the Databricks CLI. Tasks: bronze ingest → silver `MERGE` on business keys → data checks → gold. Failure emails go to the client and me |
| Data checks | Not empty (or a recorded reason); no duplicate business IDs in silver; required fields present; amounts not negative, no future dates, status from the known list; row counts and payment totals match the manifest. A failed check fails the job and gold is not updated |
| Gold | `daily_kpis` (revenue, new members, active memberships, bookings, cancellations, check-ins, attendance rate), `revenue_by_plan`, `class_utilisation` (fill rate per class and slot) |
| Re-run and backfill | Same `run_date` twice gives the same result (`MERGE`, no blind inserts); any past date can be re-run |
| Rebuild | Silver and gold can be dropped and rebuilt from bronze, which is reloaded from the volume. Proven once |
| Quota | One run a day, one day of data per run, inside the Free Edition limits |

## 12. Backup and recovery

| Item | Design |
| --- | --- |
| Database backup | CronJob at 17:00: `pg_dump -Fc` of each database → `s3-backup/postgres/<db>/<timestamp>.dump`; versioning on; kept 14 days |
| Disk snapshot | DLM daily snapshot of the EBS disk, keep 7 |
| Restore | Manual restore procedure in the runbook; automatic restore-if-empty after a rebuild |
| Redis | Append-only file on a PVC; it holds a cache and in-flight events only, so it is not backed up |

**Recovery targets** (to be measured in W4):

| Failure | RTO target | RPO target |
| --- | --- | --- |
| Pod killed | < 1 min | 0 |
| PostgreSQL pod restarted | < 2 min | 0 |
| Redis pod restarted | < 1 min | notifications in flight only |
| Instance rebooted | < 10 min | 0 |
| PROD destroyed and rebuilt | < 30 min | since the last backup (≤ 1 working day) |

## 13. Security controls

| Area | Control |
| --- | --- |
| Secrets | Parameter Store (SecureString) → External Secrets → Kubernetes Secrets; k3s secrets encryption at rest; `JWT_SECRET` required at startup; `.env` git-ignored |
| Supply chain | Pinned base images and dependencies; Trivy gate; ECR scan on push; images run as non-root |
| Network | Only port 80 public; no SSH or Kubernetes API exposure; network policies inside the cluster; `/internal` never routed |
| Identity | One role per job, all with the permissions boundary; Jenkins assumes `role-ci`; IMDSv2 required |
| Data privacy | Personal data stays in `members_db`; exports and reports carry `member_id` only |
| Repository | Secret scan in the pipeline; every commit references a ticket; history never rewritten |

## 14. Cost model

| Item | Price used | Working-hours use (Dec) | Estimate |
| --- | --- | --- | --- |
| EC2 `t3a.medium`, ap-south-1 | [$0.0246 per hour](https://www.doit.com/compute/spot/ap-south-1/t3a.medium) | PROD exists 10–30 Dec: 13 working days × 9.5 h ≈ 124 h; 150 h with testing | ~$3.70 |
| Public IPv4 address | [$0.005 per hour](https://aws.amazon.com/blogs/aws/new-aws-public-ipv4-address-charge-public-ip-insights) | 150 h, only while running | ~$0.75 |
| EBS gp3, 30 GB | about $0.09 per GB-month in Mumbai ([EBS pricing](https://aws.amazon.com/ebs/pricing); confirm in the calculator) | 21 days, charged while stopped too | ~$1.90 |
| Snapshots ($0.05/GB-month), ECR ($0.10/GB-month), S3 | small | ~5 GB snapshots, 1–2 GB images, < 1 GB S3 | ~$0.45 |
| CloudWatch, Lambda, SNS, Scheduler, Parameter Store (standard), data out | free tier | within free limits | $0 |
| DEV (laptop), GitHub, Databricks Free Edition | – | – | $0 |
| **Total for the project** | | | **about $7** |

Left running 24/7 from 10 to 30 Dec it would cost about $17, so the evening stop roughly halves the cost; a full month 24/7 would be about $24. The Cost Report at Checkpoint 4 replaces these estimates with Cost Explorer figures.

## 15. Daily schedule (Mon–Fri, Asia/Dhaka)

| Time | What happens |
| --- | --- |
| 09:00 | Scheduler starts the instance; k3s, Flux and the apps come back by themselves |
| ~09:15 | Apps ready on the new public IP (`scripts/prod-url.sh`); service hours begin at 09:30 |
| 10:00–16:00 | Generator creates realistic activity every hour |
| 16:30 | Export → S3 raw → Databricks volume → `fitops-daily` job |
| 17:00 | Database backup to S3 |
| 17:30 | EBS snapshot (DLM) |
| 18:30 | Scheduler stops the instance |

The start schedule runs on weekdays only. A cron schedule cannot skip single dates, so before each holiday (16 and 25 Dec) the start is switched off with a Terraform variable (`start_schedule_enabled = false`) and switched back on afterwards.

## 16. Decision records

Each decision has a short record in `docs/adr/`: problem, options with pros and cons, decision, why, consequences. Records are added as the project goes; the index is [adr/README.md](adr/README.md).

| DR | Decision |
| --- | --- |
| DR-1 | Application: FitOps, own code, four services |
| DR-2 | Container images: small bases, non-root, no HIGH/CRITICAL findings |
| DR-3 | Configuration from the environment; no start without `JWT_SECRET` |
| DR-4 | Frontend: unprivileged nginx routes `/api`, addresses set at start |
| DR-5 | Local run with Docker Compose |
| DR-6 | k3s for DEV and PROD |
| DR-7 | DEV: Vagrant VM built by provision.sh, with setup-dev.sh to install by hand |
| DR-8 | Jenkins for CI, Flux for GitOps |
| DR-9 | Kustomize for FitOps; Helm only for add-ons |
| DR-10 | Traefik ingress on port 80, no AWS load balancer |
| DR-11 | Replicas, autoscaling and the 4 GB memory budget |
| DR-12 | Messaging with Redis Streams |
| DR-13 | Monitoring inside PROD, plus CloudWatch and a probe |
| DR-14 | Terraform: two stacks, S3 state with native locking |
| DR-15 | Network without NAT gateway or Elastic IP |

Still to be recorded as the work reaches them: CI tool (Jenkins vs GitHub Actions), secrets and pod access to AWS, administration through SSM, backups and recovery, the Databricks pipeline, and repository standards.

## 17. Known limitations and open points

| Item | Impact | Plan |
| --- | --- | --- |
| No Elastic IP allowed | The PROD address changes each morning | `terraform output prod_url` after apply; `scripts/prod-url.sh` (lookup by tag) |
| No domain or certificate | PROD is HTTP only | Accepted (assumption A-06); designed for HTTPS behind a load balancer in the HA roadmap |
| Single server | Instance failure means downtime until recovery | Measured RTO; HA design described in the final version |
| 4 GB memory | Little headroom | Budget in 8.2; measured and adjusted in W2 |
| Laptop runs DEV, Jenkins and Docker Desktop | Memory pressure on 16 GB | Docker Desktop stopped while the DEV VM runs |
| Redis down at the moment of an event | That one notification is lost | Logged and counted; alerted by EventsLost |
| Open: my trainee ID, region and network range | Names and CIDR are placeholders | Filled in when AWS access is issued |
