# 10 Release Declaration: FitOps v1.0-final

Date: Thu 24 Dec 2026 · Ticket: #660699 · Author: Md. Rashedul Islam (trainee 30251)

## 1. Declaration

I declare **FitOps v1.0-final** released and frozen. The Git tag `v1.0-final` marks the commit that PROD runs; from the tag on, Git, ECR and PROD describe the same system. No change goes to PROD after the freeze (Thu 24 Dec, 17:00) without a new Redmine ticket.

| Item | Value |
| --- | --- |
| Tag | `v1.0-final`, annotated, on `main` (#660701) |
| PROD (Flux revision) | the tagged commit; all 5 kustomizations `READY True`, none suspended |
| Server | 1 × `t3a.medium` (2 vCPU, 4 GB + 2 GB swap), ap-south-1, k3s `v1.36.3+k3s1`, Ubuntu 24.04 |
| Built from | Git only: `infra/terraform/{bootstrap,prod}`, `clusters/prod`, `deploy/overlays/prod`, `monitoring/prod`, `platform/prod`, `databricks/` |
| Release path | PR → Jenkins (secret scan, tests, build once, Trivy gate, push to ECR) → DEV, verified → approval → PROD by digest through Git, Flux pulls (DR-25) |

## 2. What is released

### Images (ECR, immutable, pinned by digest)

| Image | Digest (first 12) | DEV | PROD |
| --- | --- | --- | --- |
| frontend | `14cc8e2398fc` | same | same |
| member-service | `ae9128e358d3` | same | same |
| membership-service | `d5cc4d82ae4a` | same | same |
| class-service (`62afd4d`) | `2099a58effa4` | same | same |
| notification-service | `15d6f8cbe634` | same | same |
| generator | `6a4e040f2c7b` | not used | hourly CronJob |
| exporter | `a297d3100461` | not used | 18:30 CronJob |

The five application images run on DEV and PROD with identical digests (`deploy/overlays/{dev,prod}/kustomization.yaml`). Generator and exporter are PROD-only jobs. Third-party images use fixed tags (PostgreSQL 17, Redis 8, exporters, monitoring chart).

### Platform

| Part | As released |
| --- | --- |
| Application | 5 services, 2 pods each (class-service HPA 2–4 at 70 % CPU), PDBs, memory limits, startup probes |
| Data | PostgreSQL 17 (3 databases, one user each), Redis 8 (cache and event stream), on the encrypted gp3 disk |
| Security | Pod Security `restricted`, 16 network policies (default deny), IMDSv2 hop 2, secrets from Parameter Store (External Secrets), SG: TCP 80 in only, admin through SSM, 9 least-privilege IAM roles |
| Monitoring | Prometheus (3 days), Alertmanager → SNS e-mail, 12 alert rules, SLO; Grafana on demand (DR-34); CloudWatch agent and 5 alarms; outside probe every 5 min |
| Backup | `pg_dump` 18:45, kept 14 days in S3; restore test 19:00 every working day; restore-if-empty after a rebuild |
| Report | export 18:30 → S3 + Databricks → bronze → 31 checks → silver (MERGE) → gold → dashboard |
| Schedule | start 07:45, stop 19:30, Mon–Fri (Asia/Dhaka) |

## 3. Release proof (Thu 24 Dec)

The last release was run end to end and recorded for the demo (story #660697).

| Time | Step | Result |
| --- | --- | --- |
| 09:31 | Demo change (PR #78, `83763a2`) built by Jenkins `fitops/main` #58 (class-service) | secret scan passed, 6/6 tests, image built once, Trivy gate passed, pushed, DEV verified |
| 09:4x | Alert drill: notification-service scaled to 0 | `FitOpsServiceUnavailable` FIRING and RESOLVED e-mails received |
| 10:16–10:26 | Approved; PROD promoted (`d09fd08`); Flux rolled out class-service `62afd4d` | outside check every second: **413 checks, 0 failed, 0 outages** |
| 10:41 | Rollback: revert of the promote commit, PR #79 (`c9a9bce`) | PROD back on `5b1f631`, no rebuild, image from ECR |
| 11:04–11:07 | Export (56 rows) and Databricks run `221951988803647` | bronze 56 s, checks 24 s, silver 40 s, gold 19 s: succeeded in 2 min 23 s |
| 11:26–11:31 | Failure drill: all class-service pods killed, then `postgres-0` | outside check every second: 209 checks, **one outage of 7 s** (HTTP 502 while no class-service pod was ready); row counts identical before and after |
| 11:54 | Roll forward: PR #80 (`1212e77`) | PROD on `62afd4d` again, same digest as DEV |

Two problems met on the way, both fixed before the release: the DEV ECR login had expired while the laptop slept (refreshed, runbook 4.22), and one Docker Hub download failed over IPv6 (base image pulled again).

## 4. Measured against the BRD

| Target (BRD 8) | Measured | Where | Met |
| --- | --- | --- | --- |
| 99 % of requests succeed in service hours | last 24 h: about 2,460 API requests, **0 server errors (100 %)** among requests that reached a service; probe: 100 % on 18, 21 and 23 Dec, 92.7 % on 22 Dec (rebuild and incident I1) | Prometheus `http_requests_total`, probe, Test Report | yes, except the drill day |
| 95 % of requests under 0.5 s | p95 **0.022 s** (22 ms) over the last 24 h, sign-up and login left out (DR-27) | Prometheus, `http_request_duration_seconds` | yes |
| A service crashes: back within 1 min | 5 s down, Ready in 15 s (D2); 0 s seen today | Test Report, section 3 above | yes |
| The server restarts: back within 10 min | at most 2 min 45 s (D6) | Test Report | yes |
| Whole PROD lost: rebuilt within 60 min | **6 min 5 s**, 0 rows lost (R2) | Test Report | yes |
| Data at risk: at most one working day | daily backup, restore tested every evening | Recovery Plan | yes |
| Daily report for the owner | every working evening; checks stop a bad day before silver | Databricks | yes |

## 5. Checks behind the release

| Check | Result | Document |
| --- | --- | --- |
| Every document against the running system | 33 claims, all match | `docs/checks/live-check-2026-12-24.md` (#660698) |
| Security review | secrets 0 (files and history); critical and high findings fixed or accepted with a reason | 09 Security Review |
| Network policies | 14/14 expected results on DEV and PROD | DR-33, runbook 4.19 |
| Recovery | 10 tests, rebuild 6 min 5 s, 0 rows lost | 08 Recovery Test Report |
| Cost | about $3.86 to 22 Dec; about $12.70 per month with the schedule (48 % saved) | 05 Cost Report |
| Decisions | DR-1 to DR-36 | `docs/adr/` |

## 6. Known limitations

Accepted for this release; details and plans in TSD section 17.

| Limitation | Impact |
| --- | --- |
| One 4 GB server | a server failure is downtime until recovery; little memory headroom, so Grafana runs only when needed |
| HTTP only, no domain | traffic not encrypted |
| Public IP changes at every start | use `scripts/prod-url.sh` |
| Monitoring chart paused in Git (DR-28) | chart changes need a manual, calm install |
| No disk snapshots (academy policy) | only the daily dumps protect the data; RPO up to one working day |
| frontend restarts a few times at each boot | harmless, Ready within minutes (runbook 4.14) |

## 7. After the release

| When | What | Ticket |
| --- | --- | --- |
| Thu 24 Dec, 19:30 | PROD stops by schedule; start schedule off for the holiday (`holiday=true`) | #660702 |
| Mon 28 Dec | start by hand, `holiday=false`, rehearsal | — |
| Tue 29 Dec | final demo from the tagged release | #660697 |
| Handover | `terraform destroy` of prod, then bootstrap, with proof (runbook 4.22) | — |
