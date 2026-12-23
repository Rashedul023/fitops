# DR-34 · Monitoring back on PROD: scale the installed parts up one at a time, Grafana only when needed

**Status:** Accepted · Wed 23 Dec 2026 · Task #660696 · Closes Test Report F2, F3, F6. Changes how DR-26 and DR-28 are operated.

**Problem.**
- After the full rebuild on 22 Dec, installing the monitoring chart together with the freshly rebuilt app overloaded the 4 GB server (Test Report I1: about 15 min down, 46 min degraded).
- Monitoring was then scaled to 0: no Prometheus alerts and no dashboards on PROD; only CloudWatch and the outside probe alerted (F6).
- The final demo (29 Dec) shows dashboards and alerts live, and the alerting must be tested before demo day.
- t3a.medium (2 vCPU, 4 GB) is the only instance type the academy allows, so a bigger server is not an option.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Scale the already installed parts up one at a time; Grafana only when someone looks** (chosen) | No Helm upgrade, so no CRD re-apply and no burst of about 150 objects (the cause of I1); each step is checked before the next; alerts (Prometheus, Alertmanager) stay on | The chart values in Git are not re-applied while the release stays paused (DR-28); Grafana needs about 1 min to start before dashboards can be shown |
| Un-pause the HelmRelease (`suspend: false`) | Everything from Git in one step | This is what overloaded the server on 22 Dec (I1) |
| Keep monitoring off until handover | Most memory free | No SLO alerts or dashboards; the demo cannot show monitoring |
| Bigger server (t3a.large, 8 GB) | Room for app and monitoring together | Not an allowed instance type; about double the server cost |

**Decision.**
1. Check first: app pods all Ready, no rebuild or release in progress, `free -m` shows more than 1.2 GB available.
2. Scale up kube-state-metrics, then the Prometheus operator. The operator starts Prometheus and Alertmanager from their existing objects (1 replica each).
3. Watch memory and load every 15 s. Stop rule: under 600 MB available, or load above 4 for minutes: scale the operator and both statefulsets back to 0.
4. Grafana stays at 0. Scale it to 1 only while dashboards are needed (screenshots, demo, investigation), then back to 0.
5. The HelmRelease stays suspended in Git (DR-28).

**Measured on 23 Dec 2026** (evidence RM-660696-01 to 03):

| Step | Result |
| --- | --- |
| Start | 1,409 MB available, no swap, load 0.11 |
| kube-state-metrics (14:27) | ready; 1,409 MB |
| Operator (14:28) | Prometheus and Alertmanager 2/2 in about 35 s; lowest 997 MB; load peak 2.54, 0.62 after 3 min; no swap |
| Check | 23 of 23 targets up; 12 FitOps alert rules loaded; AlertmanagerConfig `fitops-email` present; Flux `monitoring` and `monitoring-config` Ready |
| Grafana (14:35) | about 350 MB more: 635 MB available, 192 MB went to swap |
| Grafana back to 0 | 999 MB available |
| Test alert (amtool, 14:40) | e-mail `[FIRING] FitOps PROD: FitOpsTestAlert (test)` at 14:40, `[RESOLVED]` at 14:46 |

On 22 Dec the Helm install left 631 MB available with 1 GB in swap and a load of 6 to 7.

**Why.** The parts were already installed; only their replica counts were 0. Starting them one by one costs nothing extra and keeps every step reversible, while the alerting path (Prometheus, Alertmanager, SNS) works without Grafana. Grafana is the largest part and the least needed, so it is the one that waits.

**Consequences.**
- Prometheus alerts are back: F6 closed. A rebuild still does not install monitoring by itself (F2): Recovery Plan step 7 and runbook 4.9 describe the calm install.
- Dashboards need `kubectl -n monitoring scale deploy kube-prometheus-stack-grafana --replicas=1` first, and `--replicas=0` afterwards (runbook 4.12).
- The HelmRelease shows an old message ("Running 'upgrade' action") while it is suspended. That is expected and does nothing.
- A change to the chart values in Git does not reach PROD while the release is paused (as in DR-28).
- Demo day (29 Dec): start PROD by hand at about 07:00, scale Grafana to 1 after the app is Ready, back to 0 after the demo.
