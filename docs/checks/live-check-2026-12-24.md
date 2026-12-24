# Live check: documents against what runs (24 Dec 2026, #660698)

PROD and AWS read on Thu 24 Dec 2026, 08:21–08:24 Dhaka, 35 minutes after the scheduled start. Read-only commands (runbook 4.20 and the live-check block of #660698); account ID masked. Every line below was compared with the Technical Specification 2.0, the Runbook 2.0 and the decision records.

## PROD (k3s)

| Claim in the documents | Live | Match |
| --- | --- | --- |
| k3s `v1.36.3+k3s1` on Ubuntu 24.04 (TSD 6.4, `dev/versions.env`) | `v1.36.3+k3s1`, Ubuntu 24.04.5, node Ready | yes |
| 2 GB swap, `swappiness=10` | `/swapfile 2G` (440 MB used after boot), `10` | yes |
| 2 replicas per service, 1 per exporter, PostgreSQL and Redis 1 (TSD 8.2) | 5 × `2/2`, exporters `1/1`, StatefulSets `1/1` | yes |
| class-service HPA 2–4 at 70 % CPU | `2 / 4`, `cpu: 15%/70%` | yes |
| PDB `minAvailable: 1` per stateless service | 5 PDBs, min 1 | yes |
| Memory requests/limits: services 96/192 Mi, frontend 16/64, PostgreSQL 128/384, Redis 32/96 | exactly those; exporters 24/64 and 16/48 | yes |
| App images pinned by digest; exporters on official images with fixed tags (security review F8) | 5 × `@sha256:`; `postgres-exporter:v0.19.1`, `redis_exporter:v1.89.0` | yes |
| CronJobs: generator `0 9-18 * * 1-5`, export `30 18`, backup `45 18`, restore test `0 19`, Asia/Dhaka (TSD 15) | exactly those, none suspended | yes |
| 16 network policies in PROD (DR-33) | `16` | yes |
| Pod Security: `fitops-prod` restricted; `monitoring` privileged, warn baseline (TSD 8.1) | exactly those labels | yes |
| Secrets from Parameter Store through External Secrets (DR-17) | `fitops-secrets SecretSynced True` | yes |
| Grafana at 0, Prometheus 3 days / 3 GB, 23 targets, 12 alert rules, HelmRelease paused (DR-28, DR-34) | `replicas=0`, `3d / 3GB`, `23 up`, `12`, `SUSPENDED True` | yes |
| Last night's jobs under the network policies | export 178 rows + Databricks run; backup complete; restore test `problems=0` (1.72 s) | yes |
| Flux on the newest `main` | all 5 Kustomizations on `4be61f23` (PR #76) | yes |

## AWS

| Claim in the documents | Live | Match |
| --- | --- | --- |
| t3a.medium, IMDSv2 required, hop limit 2 (TSD 6.4) | `t3a.medium required 2` | yes |
| gp3 30 GB, encrypted | `30 gp3 True` | yes |
| Start Mon–Fri 07:45, stop daily 19:30, Asia/Dhaka (DR-35) | `cron(45 7 ? * MON-FRI *)`, `cron(30 19 * * ? *)`, both ENABLED | yes |
| Probe every 5 min in working hours; snapshot schedule off (DR-30) | probe `cron(0/5 8-19 ? * MON-FRI *)` ENABLED; snapshot DISABLED | yes |
| 9 IAM roles (TSD 6.5) | `9` | yes |
| 8 ECR repositories, immutable tags, scan on push (TSD 6.1) | 8, all `IMMUTABLE True` | yes |
| 3 log groups, 7 days (TSD 10) | cloud-init, containers, syslog: `7` | yes |
| 5 alarms: disk, memory, 2 status checks, probe | all 5, all `OK` | yes |
| Backups kept 14 days | `expire-old-backups Enabled 14` | yes |

## Gaps found and fixed

| Gap | Fix |
| --- | --- |
| The frontend restarts a few times at every start (`host not found in upstream "member-service"`, 24 Dec 07:46): not in any document | Runbook 4.14 row and TSD 17 known limitation; harmless, a later fix in the nginx template |
| README layout from Day 1, missing document index | README rewritten (layout + document table) |
| Architecture page and diagram page still showed the design (snapshots, 09:00/18:30, HPA 2–3, checks after silver, role-ci "SSM") | Matched to what runs (architecture 1.1) |
| DR-29 said Jenkins runs as a container | Systemd service installed from the Jenkins apt repository |
| Project plan showed only the planned hours and cost | One line with the real hours and measured cost |

Result: every checked claim matches what runs; five document gaps fixed in the same PR.
