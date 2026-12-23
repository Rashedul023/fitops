# FitOps Recovery Plan

**Version:** 1.1 · **Date:** 2026-12-23 (1.1: monitoring back on PROD, DR-34) · **Owner:** Md. Rashedul Islam (trainee 30251) · Task #660690

What can fail in FitOps PROD, what brings it back by itself, what the operator does when it does not, and how long it takes. The measured times are in the [Recovery Test Report](08-recovery-test-report.md); the commands are in the [Runbook](06-runbook.md).

## 1. Scope and promises

PROD is one EC2 server (`trainee-30251-fitops-ec2-app-01`, ap-south-1) running k3s with Flux, the FitOps services, PostgreSQL, Redis and monitoring. Service hours are working days 09:30–18:00 Dhaka; the server is stopped 19:30–07:45 on purpose (that is not an outage).

| Failure | RTO target | RPO target | Source |
| --- | --- | --- | --- |
| A service pod crashes or is killed | < 1 min | 0 | BRD 8, TSD 12 |
| The notification worker stops | < 1 min | 0 (events wait in Redis) | TSD 12 |
| PostgreSQL pod restarted | < 2 min | 0 | TSD 12 |
| Redis pod restarted | < 1 min | notifications in flight only | TSD 12 |
| Server rebooted | < 10 min | 0 | BRD 8, TSD 12 |
| Whole PROD lost, rebuilt from code and backup | < 30 min (BRD: 60 min) | since the last backup, at most one working day | BRD 8, TSD 12, DR-32 |

RTO = time from the failure until members can use the site again. RPO = data that may be lost.

## 2. What protects the data and the system

| Layer | Protection | Where | Proven by |
| --- | --- | --- | --- |
| Code, manifests, infrastructure | Git (GitHub) and Flux; Terraform for AWS | `deploy/`, `clusters/prod`, `infra/terraform/prod` | Rebuild drill |
| Images | ECR, pinned by digest in Git | `trainee-30251-fitops-ecr-*` | Rebuild drill |
| Secrets | Parameter Store `/trainee-30251/fitops/*` through External Secrets | outside the prod stack | Rebuild drill |
| Database | `pg_dump` of the 3 databases + roles, 18:45 Mon–Fri, kept 14 days, versioned and encrypted | `s3://trainee-30251-fitops-s3-backup/postgres/<date>/` (DR-30) | `restore-test` every evening at 19:00 (DR-32) |
| Database after a rebuild | Restore-if-empty in PostgreSQL's first start | PROD overlay (DR-32) | Rebuild drill |
| Report data | S3 raw bucket + Databricks; gold can be rebuilt from silver, silver from raw | DR-31, `fitops-rebuild` job | #660687 |
| Monitoring (Prometheus, Alertmanager, Grafana) | Helm chart paused in Git (`suspend: true`, DR-28); installed only on purpose | `monitoring/prod/stack` | Rebuild drill (finding F2) |
| Disk snapshot | Not available: the academy policy denies `ec2:CreateSnapshot` (DR-30 update) | — | — |

Redis holds only a cache and in-flight events; it is not backed up.

## 3. Detection

| Signal | Who sees it | How |
| --- | --- | --- |
| SLO and pod alerts (Alertmanager) | e-mail through SNS | Runbook 4.13. Off from 22 Dec 18:47 (incident I1) until **23 Dec 14:28**, when the installed parts were scaled up again one at a time (DR-34); Grafana runs only when needed |
| Outside probe and CloudWatch alarms (server status, `StatusCheckFailed_System` with recover action) | e-mail | Runbook 4.16 |
| Failed backup, export, restore test (CronJob runs) | `kubectl -n fitops-prod get jobs`; Databricks failure e-mail for the report | Runbook 4.15, 4.17, 4.18 |
| Members report errors | the gym owner tells the operator | — |

## 4. Recovery per failure

| # | Failure | What happens by itself | What the operator does | Runbook |
| --- | --- | --- | --- | --- |
| 1 | One service pod dies | Deployment starts a new pod; the second replica keeps serving; PDB keeps one pod during drains | Nothing. If it keeps restarting: `kubectl -n fitops-prod describe pod`, logs, roll back the release | 4.11, 4.14 |
| 2 | All pods of one service die | New pods start; requests to that service fail until one is Ready | Same as 1; check the last release | 4.11, 4.14 |
| 3 | Notification worker stops | Bookings still work; events stay in the Redis stream; a new worker reads them, and unacknowledged ones are claimed again (`XAUTOCLAIM`) | Check `XINFO GROUPS fitops-events`: pending and lag return to 0 | 4.14 |
| 4 | PostgreSQL pod restarts | StatefulSet starts postgres-0 on the same volume; services reconnect; restore-if-empty does nothing (volume not empty) | Check counts; if the volume is lost, see 6 | 4.15, 4.18 |
| 5 | Server reboots or AWS recovers it | k3s, Flux and all pods start again from the same disk | Wait; if the site is not back in 10 min: SSM shell, `kubectl get pods -A`, `flux get kustomizations` | 4.9, 4.14 |
| 6 | Server, disk or the whole prod stack lost | Nothing until Terraform runs | Take a manual backup if the server still runs; `terraform plan`/`apply`; restore-if-empty loads the newest backup; check counts and the exporter user | 4.9, 4.18 |
| 7 | Bad data written (wrong release, mistaken delete) | Nothing | Stop the service; restore that one database from the last good backup by hand | 4.15 |
| 8 | A backup is broken | `restore-test` fails at 19:00 | Run the backup again (4.15) and a manual restore test; fix before the next rebuild | 4.15, 4.18 |
| 9 | Report pipeline fails | Databricks e-mail; data stays in S3 raw | Re-run or backfill the day | 4.17 |
| 10 | Server overloaded: memory full, swap in use, node `NotReady`, pods evicted or not Ready | Nothing; it can get worse as pods restart together | Find the cause (`free -m`, `vmstat 1 5`: high `si`/`so`); stop what is not needed for members first (monitoring: suspend the HelmRelease, scale the operator, deployments and statefulsets in `monitoring` to 0, and pause it in Git); if pods still do not settle, reboot (swap is cleared, the app starts alone); check `counts` | Test Report I1 |

## 5. Full rebuild, step by step (failure 6)

1. If the server still answers: manual backup (`postgres-backup-manual-<HHMM>`), wait for Complete, save `counts`.
2. Laptop: `terraform plan -no-color` in `infra/terraform/prod`; check the plan, then apply it (or destroy then apply for a clean rebuild).
3. `bash scripts/wait-prod.sh`: waits until the web page and an API route answer.
4. SSM shell: `kubectl -n fitops-prod logs postgres-0 -c fetch-backup` and `... -c postgres | grep restore-if-empty`: the backup date and `errors=0`.
5. `counts` compared with step 1; `kubectl -n fitops-prod get job exporter-db-user` is Complete (it may show 1–2 failed tries from before PostgreSQL finished its restore; that is expected).
6. Note the new public IP (`terraform output`); Databricks and S3 need no change.
7. Monitoring is **not** installed by the rebuild (chart paused, DR-28). Install it only when the app has run calmly for at least 15 min and `free -m` shows more than 1.5 GB available: PR `suspend: false`, watch `free -m` and the node, then PR `suspend: true`. Never install it together with the rebuilt app: on 22 Dec that overloaded the server (Test Report I1). Once installed, scale Grafana to 0 (DR-34).

## 6. Decisions to escalate

| Situation | Decide with |
| --- | --- |
| Restoring means losing the day's activity (RPO larger than zero) | Gym owner (client) before restoring |
| Restore of one database over live data (failure 7) | Gym owner; take a backup of the current state first |
| A failure the plan does not cover, or an academy guardrail blocks the fix | Instructor; never work around a guardrail |

## 7. Testing this plan

| Test | How often | Evidence |
| --- | --- | --- |
| Restore test (newest backup into scratch databases, row counts) | Every working evening, 19:00, automatic | `restore-test` job log |
| Failure drills 1–5 of the Test Report | Before each checkpoint, and after a change to the platform | Test Report |
| Full rebuild drill | Before each checkpoint | Test Report, runbook 4.9 |

## 8. Known limits

- One server in one Availability Zone: an AZ failure means a rebuild (failure 6). The final TSD describes the highly available version.
- RPO for an unplanned loss is up to one working day (one backup per evening). More frequent backups or WAL archiving would cut this, at extra cost.
- No disk snapshots (academy policy); the dumps in S3 are the only copy of the data.
- Every rebuild gives a new public IP (DR-15).
- The server has 4 GB of memory (t3a.medium is the only type the academy allows). The app and the monitoring stack fit when running, but not when starting together; above that the server swaps and slows down until probes fail (Test Report I1).
- Without monitoring, the alert e-mails come only from the outside probe and CloudWatch (server and site down), not from the SLO rules.
