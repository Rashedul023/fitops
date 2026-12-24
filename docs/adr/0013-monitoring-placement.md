# DR-13 · Monitoring: inside PROD, plus CloudWatch and an outside probe

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** PROD must be watched with dashboards, an SLO and email alerts. Only one server is allowed, and the laptop is not always on.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **In PROD + CloudWatch + outside probe** (chosen) | Alerts even when the laptop is off; nothing exposed; rebuilt from Git; probe catches a dead server | ~600 MB of PROD memory |
| In the DEV VM, watching PROD | Saves ~600 MB on PROD | Alerts stop when the laptop sleeps or is off; PROD must open metrics ports; PROD IP changes every morning; not rebuilt with PROD; DEV becomes PROD's control centre |
| Separate monitoring server | Clean separation | Not allowed (one server) |
| AWS managed Prometheus / Grafana | Nothing to run | Paid; may not be allowed |
| Grafana Cloud / SaaS | Free tier | Third-party services not allowed |

**Decision.**

| Environment | Monitoring |
| --- | --- |
| Local | None (each service's `/metrics` can be opened directly) |
| DEV | Same stack, smaller, alerts only in Grafana: to test dashboards and rules first |
| PROD | Prometheus (3-day retention), Alertmanager → SNS email, Grafana, kube-state-metrics, node-exporter |
| AWS | CloudWatch agent and alarms; Lambda probe every 5 minutes |

**Why.** Monitoring must live where PROD lives. In the DEV VM it would stop whenever the laptop is off, need extra public ports on PROD, break every morning when the PROD IP changes, and sit outside the `terraform destroy` / `apply` rebuild. Inside PROD it works whenever PROD runs, exposes nothing, and comes back from Git after a rebuild. CloudWatch and the probe run outside the server, so they still alert when the server, k3s or Prometheus is down. DEV keeps a smaller copy only to test dashboards and alert rules before Flux promotes them.

**Consequences.** About 600 MB of PROD memory goes to monitoring (included in DR-11). No Loki: logs go to CloudWatch, kept 7 days.

**Update (Thu 24 Dec 2026).** DEV runs no monitoring: the DEV VM runs FitOps only (`clusters/dev` has no monitoring), to save laptop memory for Jenkins and k3s. Dashboards and rules are checked on PROD, with Grafana started only when needed (DR-34). TSD section 0 records the change; the architecture picture no longer shows monitoring in DEV.
