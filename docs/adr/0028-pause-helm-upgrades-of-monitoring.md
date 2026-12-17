# DR-28 · Pause Helm upgrades of the monitoring chart; change monitoring without Helm

**Status:** Accepted · Thu 17 Dec 2026 · #660672, #660674. Changes how DR-26 is operated.

**Problem.**
- On 17 Dec a small change to the chart values (the Grafana memory trim, PR #49) started a Helm upgrade of kube-prometheus-stack.
- The upgrade re-applies the chart's large CRDs and about 150 objects and runs setup jobs, and the operator and Prometheus react at the same time.
- With about 490 MB available on the 4 GB server this caused heavy swapping:
  - probes timed out and CoreDNS stopped answering for a while;
  - Flux's helm-controller lost its lease;
  - FitOps pods were restarted (no data lost).
- Flux retried the upgrade, which kept the server overloaded.
- The server size is fixed (one t3a.medium, AWS guideline).

**What was done (17 Dec, 16:15–16:40).**
1. Stopped the retries: suspended the `monitoring` Kustomization and the HelmRelease, and restarted helm-controller to cancel the running upgrade.
2. Scaled Grafana to 0 for a few minutes to free about 500 MB; the server recovered and FitOps came back without intervention.
3. Reverted PR #49 in Git (the running release had never changed).

**Options**

| Option | Pros | Cons |
| --- | --- | --- |
| **Keep the chart's Helm release as it is (`suspend: true` in Git); change monitoring through plain objects in `monitoring-config`** (chosen) | No more Helm upgrades on PROD; rules, the e-mail route (AlertmanagerConfig), exporters and dashboards still change through Git and Flux; Git says what really happens | Chart values (sizes, versions) can't change for now; a rebuild needs `suspend: false` for the first install |
| Retry the upgrade at a quiet moment | Nothing to change | Same risk again; Flux retries make a failure worse |
| Lighter upgrades (no CRD replace, no setup jobs) | Values could change again | Still a full Helm upgrade on a full server; not testable safely before Checkpoint 3 |
| Remove Grafana from PROD (laptop Grafana) | Frees ~500 MB for good | Dashboards only when the laptop runs; can be done later if memory stays tight |

**Decision.**
- `spec.suspend: true` on the HelmRelease in Git, with a comment pointing here.
- The `monitoring` Kustomization uses `wait: false`: a paused release never reports Ready, and `monitoring-config` must not be blocked by it.
- Monitoring changes go through `monitoring/prod/config` only: PrometheusRule, AlertmanagerConfig, ServiceMonitor/PodMonitor, exporters, dashboard ConfigMaps. None of these needs Helm, and the operator or the Grafana sidecar applies them live.
- Grafana stays on PROD at 1 replica. Before a release or a load test, check `free -m`; under about 600 MB available, scale Grafana to 0 for the duration (runbook 4.13).

**Consequences.**
- The chart stays at 96.5.0 with the values of 17 Dec morning until this DR is revisited (for example after the Week 4 work, with memory measured first).
- **Full rebuild of PROD** (runbook 4.9): set `suspend: false` in a PR before (or right after) `terraform apply`, so Flux installs the chart on the new, empty server (installing worked fine with 1.6 GB available). Set it back to `true` afterwards.
- This incident is real evidence for must-have 6 ("failures do not scare us"): what happened, how it was contained, and what changed. Write it up in the failure-test notes in Week 4.
