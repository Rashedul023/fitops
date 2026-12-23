# FitOps Recovery Test Report

**Version:** 1.1 · **Date:** 2026-12-23 (1.0: 22 Dec; 1.1: D3 note corrected, F2, F3 and F6 closed by DR-34) · **Tester:** Md. Rashedul Islam (trainee 30251) · Tasks #660689, #660690

Measured results of the restore tests, the full rebuild, the failure drills and one real incident on PROD on Tue 22 Dec 2026. The plan they test is the [Recovery Plan](07-recovery-plan.md); the targets come from BRD section 8 and TSD section 12. All times are Dhaka time.

## 1. Summary

| # | Test | Target RTO / RPO | Measured RTO | Data lost | Result |
| --- | --- | --- | --- | --- | --- |
| R1 | Restore the newest backup into scratch databases | restores, counts match | 2.41 s (3 databases), download 8.37 s | 0 rows | Pass (after fix F1) |
| R2 | Full rebuild: `terraform destroy` + `apply`, restore-if-empty | < 30 min / ≤ 1 day | **6 min 5 s** to PROD READY | **0 rows** | Pass (monitoring not installed: F2) |
| I1 | Real incident: monitoring install overloaded the rebuilt server | < 10 min (server) | about 15 min down, 46 min until fully healthy | 0 rows | Recovered; targets missed (F3) |
| D1 | One pod of each service killed | 0 failed requests | pods Ready in 20 s | 1 of 205 requests failed | Partly (F4) |
| D2 | All class-service pods killed | < 1 min / 0 | 5 s down, pods Ready in 15 s | 0 | Pass |
| D3 | Notification worker stopped while bookings come in | < 1 min / 0 events | worker back within about 1 min (Flux restored it) | **0 events** (10 new, all delivered) | Pass (F7) |
| D4 | PostgreSQL pod killed | < 2 min / 0 | 14 s, no outage seen from outside | 0 rows | Pass |
| D5 | Redis pod killed | < 1 min | 14 s, no outage seen from outside | — | Pass |
| D6 | Server rebooted | < 10 min / 0 | at most 2 min 45 s | 0 rows | Pass |
| R3 | Scheduled restore test on the rebuilt server (19:00) | counts match | 1.90 s | 0 rows | Pass |

### RTO and RPO at a glance

RTO = how long members could not use FitOps (or, where no outage was seen, how long until every pod was Ready again). RPO = data lost, from exact row counts before and after (events for the worker).

| Failure | RTO target | RTO measured | RPO target | RPO measured | Met |
| --- | --- | --- | --- | --- | --- |
| One pod of each service (D1) | < 1 min, 0 failed requests | 20 s to Ready; 1 of 205 requests failed | 0 | 0 | RTO yes, 0-errors no (F4) |
| All pods of one service (D2) | < 1 min | **5 s** down (Ready in 15 s) | 0 | 0 | Yes |
| Notification worker (D3) | < 1 min | about 1 min (Flux restored it); bookings never down | 0 events | **0 events** | Yes |
| PostgreSQL pod (D4) | < 2 min | **14 s**, no outage seen | 0 | **0 rows** | Yes |
| Redis pod (D5) | < 1 min | **14 s**, no outage seen | in-flight only | none seen | Yes |
| Server reboot (D6) | < 10 min | **≤ 2 min 45 s** | 0 | **0 rows** | Yes |
| Full rebuild, planned (R2) | < 30 min (BRD 60 min) | **6 min 5 s** | ≤ 1 working day | **0 rows** (manual backup first) | Yes |
| Full rebuild, unplanned (by design) | < 30 min | about 6 min + time to notice | ≤ 1 working day | since the last 18:45 backup | Design (DR-32) |
| Server overloaded (I1, real) | < 10 min | **about 15 min** down, 46 min until fully healthy | 0 | **0 rows** | RTO no (F3) |

**How it was measured.** `scripts/wait-prod.sh` (laptop, every 25–30 s until web page and API answer 200) gives the rebuild and reboot times. `scripts/outage-timer.sh` (laptop, one request per second to `/api/classes/sessions`) gives the time members could not use the site. `scripts/request-loop.sh` (laptop, about one request every 0.6 s) counts failed requests. `wait_ready` (PROD shell) gives the seconds until every pod in `fitops-prod` is Ready. `counts` (runbook 4.18) gives exact row counts of the 7 tables before and after.

## 2. R1 · Restore test (#660689, morning)

Manual backup `postgres-backup-manual-1019` (uploaded 10:20, folder `postgres/2026-12-22/`), then `restore-test-manual-1032` at 10:32.

The first run (`restore-test-manual-1020`, 10:20) **failed**: the AWS CLI joins the pages of a listing and drops `KeyCount`, so every folder looked incomplete and the test found no backup. The same lookup was in restore-if-empty, which would have started PostgreSQL empty after a rebuild. Fixed before the rebuild (finding F1).

| Table | Rows in backup | Rows live | Result |
| --- | --- | --- | --- |
| members_db.members | 216 | 216 | same |
| billing_db.payments | 152 | 152 | same |
| billing_db.plans | 3 | 3 | same |
| billing_db.subscriptions | 152 | 152 | same |
| classes_db.bookings | 177 | 177 | same |
| classes_db.sessions | 76 | 76 | same |
| classes_db.trainers | 4 | 4 | same |

| Step | Time |
| --- | --- |
| Download and checksum (container `download`, 4 × OK) | 8.37 s |
| Restore members_db / billing_db / classes_db | 0.09 s / 0.17 s / 0.15 s |
| Whole test (container `restore`), `problems=0` | 2.41 s |

Evidence: RM-660689-01a (failed lookup), RM-660689-01, RM-660689-02.

## 3. R2 · Full rebuild with restore-if-empty (#660689)

Before: `terraform plan` showed no change except the public IP output after the morning start. The 17:00 generator run finished at 17:01; nothing wrote to the database until 18:00. The destroy plan listed 46 resources, all in the prod stack; S3, ECR, Parameter Store and the Terraform state are outside it and stayed.

| Moment | Time |
| --- | --- |
| Manual backup complete (`postgres-backup-manual-1702`, files 17:02:22) | 17:02:25 |
| `terraform destroy` started (saved, reviewed plan) | 17:14:30 |
| Destroy finished (46 destroyed) | 17:15:17 |
| Plan (46 to add) and `apply` finished | 17:16:23 |
| Web page answers 200 (API 502: services wait for PostgreSQL) | 17:19:21 |
| `fetch-backup`: backup 2026-12-22 fetched and checked (4 × OK) | 17:20:01 (6.74 s) |
| `restore-if-empty: finished in 0.61 s, backup 2026-12-22, errors=0` | 17:20:05 |
| `wait-prod.sh`: PROD READY (web and API 200) | 17:20:35 |
| **Total: destroy start to PROD READY** | **6 min 5 s** |

| Table | Before (old server, 17:02) | After (new server) | Difference |
| --- | --- | --- | --- |
| members_db.members | 242 | 242 | 0 |
| billing_db.payments | 168 | 168 | 0 |
| billing_db.plans | 3 | 3 | 0 |
| billing_db.subscriptions | 168 | 168 | 0 |
| classes_db.bookings | 198 | 198 | 0 |
| classes_db.sessions | 76 | 76 | 0 |
| classes_db.trainers | 4 | 4 | 0 |

`counts | diff before.txt -` printed **SAME ROWS AS BEFORE**. Restore per database: members_db 0.13 s, billing_db 0.19 s, classes_db 0.15 s.

After the rebuild: Job `exporter-db-user` Complete (two failed tries first, while PostgreSQL was still restoring and listened only on its socket; the Job retries by design). Flux: `apps`, `platform`, `fitops-cluster`, `monitoring` Ready on `112ca6b`; `monitoring-config` **not Ready**: the monitoring chart is paused in Git (DR-28), so a new server never installs it and the `AlertmanagerConfig` type does not exist (finding F2). New server `i-05bf76818888ad2ba`, new IP 13.235.99.132.

**Data lost: 0 rows.** A planned rebuild with a manual backup just before loses nothing; an unplanned loss loses the activity since the last 18:45 backup.

Evidence: RM-660689-03 to RM-660689-06.

## 4. I1 · Incident: monitoring install overloaded the rebuilt server

Not planned. Following runbook 4.13, the monitoring chart was un-paused (PR #69, `d167cce`) to install it on the new server.

| Time | What happened |
| --- | --- |
| 17:59:40 | Chart install starts: Prometheus, Alertmanager, Grafana, operator, kube-state-metrics, node-exporter |
| 18:01–18:10 | Operator restarted twice (liveness probe timeouts); Kubernetes API answers late; 631 MB available, 1 GB in swap, load 6.1 |
| about 18:11 | Node `NotReady`; pods evicted; CoreDNS, traefik and the app go down |
| 18:17 | `api=000` from inside the server |
| 18:26:40 | Node Ready again, `api=200`; most pods still restarting, every second replica not Ready |
| 18:30 | Daily export starts, finishes after 14 min (normally under 1 min) |
| 18:41–18:47 | Monitoring HelmRelease suspended, operator, deployments and statefulsets scaled to 0; pause back in Git (PR #70, `6058262`) |
| 18:45 | Backup CronJob cannot start (Pending), later `Init:Error` |
| 18:50 | Still overloaded: load 7.06, all app pods and traefik 0/1; `vmstat`: swap-in 3,000–7,700 KB/s, up to 32 % I/O wait |
| 18:54:40 | Reboot (swap cleared; monitoring stays at 0) |
| 18:57:25 | PROD answers; all pods 1/1, 1,357 MB available |
| 18:58:37 | Manual backup `postgres-backup-manual-1858` |

**Cause.** The 4 GB server cannot start the monitoring stack together with an app that is itself still settling after a rebuild. Memory ran out, the kernel swapped, everything slowed down until health probes failed, the node went NotReady and pods restarted together, which kept the load high (the DR-28 risk).

**Recovery time.** Members could not use the site for about **15 min** (about 18:11 to 18:26:40); the platform was fully healthy again **46 min** after the start (18:57:25), after monitoring was stopped and the server rebooted. **Data lost: 0 rows**: the counts at 18:52 equal the rebuild counts plus exactly the rows of the 18:00 generator run (members +2, subscriptions +2, payments +2, bookings +4).

Evidence: RM-660689-07 (recovered), the outputs in this section.

## 5. Failure drills (#660690)

| # | When | What was done (PROD shell) | Expected | Observed | Pods Ready again | Site down | Data | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| D1 | 19:06:45 | deleted 1 pod each of member-, membership-, class-service and frontend | other replica serves; 0 failed | 205 requests, 204 ok, 1 failed (HTTP 502 at 19:06:59) | 20 s | one request | — | Partly (F4) |
| D2 | 19:11:43 | deleted all class-service pods | new pods in < 1 min | DOWN 19:11:56 (HTTP 000), UP 19:12:01; 89 checks, 4 failed | 15 s | 5 s | — | Pass |
| D3 | 19:25–19:27 | scaled notification-service to 0, ran the generator (`gen-drill-1926`), scaled back to 2 | events wait in the stream, processed after restart | before: entries-read 14, lag 0; after the generator: entries-read 24, lag 0, pending 0, 10 consumers (8 before): Flux had already put the 2 replicas back and they read all 10 new events | ready 2 s after scale-up (already running) | 0 s (bookings never depend on the worker) | 0 events lost | Pass (F7) |
| D4 | 19:15:16 | deleted postgres-0 | same volume; `fetch-backup` does nothing | `nothing to fetch`; 139 checks, 0 failed | 14 s | 0 s seen | 0 rows (SAME) | Pass (F5) |
| D5 | 19:19:36 | deleted redis-0 | append-only file on its volume; API keeps working | no DOWN line in 90 s of checks | 14 s | 0 s seen | — | Pass |
| D6 | 18:54:40 | `systemctl reboot` (also the last step of I1) | k3s and all pods return | PROD READY at 18:57:25 | — | ≤ 2 min 45 s | 0 rows (SAME) | Pass |

R3: the first scheduled restore test on the rebuilt server, `restore-test-29965740` at 19:00, restored the 18:58 backup in 1.90 s: members 244, payments 170, plans 3, subscriptions 170, bookings 202, sessions 76, trainers 4, all `same`, `problems=0`.

A first D3 attempt at 19:21 was incomplete: the generator run `gen-drill-1921` ran and completed, but the scale-to-0 step was lost in a garbled paste, so the worker was never stopped. The drill was repeated line by line at 19:25.

Evidence: RM-660690-01 to RM-660690-08.

## 6. Findings and follow-ups

| # | Finding | Impact | Action |
| --- | --- | --- | --- |
| F1 | The newest-backup lookup read `KeyCount` from a paged listing and got `None`; restore-if-empty would have started PostgreSQL empty after a rebuild | A rebuild would have lost all data without an error | Fixed before the rebuild: one-page listing, any unexpected answer fails (PR #68, `112ca6b`); found by the restore test |
| F2 | A rebuild does not install monitoring: the chart is paused in Git (DR-28); runbook 4.13 says to un-pause first, the step was missed | No Prometheus alerts after a rebuild, silently | Recovery Plan section 5 step 7 and failure 10. **Closed 23 Dec:** the calm install is described in DR-34 and runbook 4.9 |
| F3 | Installing monitoring right after the rebuild overloaded the 4 GB server (I1) | 15 min outage, 46 min degraded, 18:45 backup missed (manual backup at 18:58) | Monitoring stays at 0 on PROD until a decision on 23 Dec: install it alone at a calm time, keep Grafana at 0 unless needed, give the app priority over monitoring, limit Prometheus memory; revisit the swap size. **Closed 23 Dec (DR-34):** parts scaled up one at a time, lowest 997 MB available, Grafana only when needed |
| F4 | One request failed while a pod was being stopped (D1) | A member may see one error during a rollout or pod loss | Add a short `preStop` pause so the Service stops routing to a pod before it shuts down |
| F5 | The checked endpoint may be served partly from the Redis cache, so a short database gap may not be visible from outside (D4) | D4 outage may be under-reported | Repeat D4 with a write request (a booking) |
| F6 | Prometheus alerts are off on PROD since 18:47 (monitoring at 0) | Only the outside probe and CloudWatch alert | **Closed 23 Dec 14:28 (DR-34):** 23 of 23 targets up, 12 rules loaded, test alert e-mailed (FIRING 14:40, RESOLVED 14:46) |
| F7 | In D3, Flux restored the stopped worker (replicas from Git) within about a minute, before the generator finished, so the queue never grew (lag stayed 0) | No events lost, but the "events wait while the worker is down" state was not observed | Good self-healing; to watch the queue grow, suspend the `apps` Kustomization during the drill (runbook 4.14) and resume it after |

## 7. Conclusion

Backups are proven, not assumed: the restore test passed in the morning and again on its own at 19:00 on the rebuilt server, and it found and stopped a lookup bug that would have lost all data in a rebuild. A full rebuild of PROD from code came back in **6 min 5 s with 0 rows lost** (DR-22 superseded by DR-32). Pod, worker, PostgreSQL, Redis and server failures recovered in 5 s to under 3 min with no data or events lost. The real incident showed the limit of the 4 GB server: monitoring must not start together with a freshly rebuilt app, and until it was reinstalled with care on 23 Dec (DR-34), PROD relied on the outside probe and CloudWatch for alerts.
