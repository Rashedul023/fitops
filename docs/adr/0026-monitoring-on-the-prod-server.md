# DR-26 · Monitoring: kube-prometheus-stack on the PROD server, UIs only through SSM

**Status:** Accepted · Thu 17 Dec 2026 · Tasks #660672, #660673 (story #660671)

**Problem.** Every FitOps service's health must be collected and visible at a glance, with alerts later. There is one 4 GB server, only port 80 is open, everything is deployed by Flux from Git, and nothing secret may go into Git.

**Options: what to run**

| Option | Pros | Cons |
| --- | --- | --- |
| **kube-prometheus-stack (Helm chart) through a Flux HelmRelease, PROD only** (chosen) | One chart: Prometheus Operator, Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter, default Kubernetes rules and dashboards; ServiceMonitors make "what to scrape" a file in Git | About 0.7 GB of RAM on a 4 GB server; about 8 images to pull |
| Separate Prometheus and Grafana charts | Lighter | No operator, so no ServiceMonitors; scrape config and rules by hand |
| AWS Managed Prometheus / Grafana Cloud | No RAM used on the server | Costs money; needs an agent, credentials and outbound access; not in the allowed services |
| Also on DEV | Try changes there first | The DEV VM's RAM goes to Jenkins; users are on PROD |

**Options: how to open the UIs**

| Option | Pros | Cons |
| --- | --- | --- |
| **NodePort (blocked by the security group) + SSM port forwarding** (chosen) | No public port; access is my IAM user, like the SSM shell; no cost | Needs the Session Manager plugin; one tunnel per UI |
| Ingress on port 80 | Easy URL | Grafana password over plain HTTP; Prometheus and Alertmanager have no login |
| Open ports 3000 / 9090 in the security group | Simple | Breaks "only port 80 open" |

**Decision.**
- Flux Kustomization `monitoring` (`./monitoring/prod/stack`, depends on `platform`) installs the chart, version range `>=96.0.0 <97.0.0`, CRDs created and updated by Flux (`CreateReplace`).
- Flux Kustomization `monitoring-config` (`./monitoring/prod/config`, depends on `monitoring`) holds the ServiceMonitors, the Traefik PodMonitor, the PostgreSQL / Redis exporters and the dashboards. Two steps, because the CRDs must exist before Flux can apply objects that use them.
- `apps` does not depend on monitoring, so a monitoring problem never blocks a release.
- Scraped: the 4 API services (`/metrics` on port `http`), PostgreSQL (postgres_exporter), Redis (redis_exporter), Traefik, kubelet/cAdvisor, API server, CoreDNS, kube-state-metrics, node-exporter. k3s has no separate controller-manager, scheduler, proxy or etcd pods, so those jobs and their rules are off.
- Prometheus: 30 s scrape, **3-day retention and at most 3 GB**, 4 Gi local-path volume, memory 384 Mi request / 1 Gi limit. Every other part has a memory limit too.
- Grafana: admin password from Parameter Store (`/trainee-30251/fitops/grafana-admin-password`) through External Secrets; no Grafana volume, because dashboards and the data source come from Git.
- Dashboards (#660673): JSON files in Git → ConfigMaps labelled `grafana_dashboard: "1"` → loaded by Grafana's sidecar into the "FitOps" folder. UI edits are not saved.
- SLO: first shown as 99.5 % / 250 ms; **replaced by DR-27** (99 % of API requests without 5xx, p95 under 500 ms).

**Consequences.**
- About 0.7 GB more RAM is used. Check `free -m` before and after; if the server gets tight, lower Prometheus' limit or drop noisy metrics first.
- `monitoring` runs Pod Security `privileged` (node-exporter reads the host). `fitops-prod` stays `restricted`, and the exporters there follow it.
- postgres_exporter logs in as `postgres` (read-only queries). A `pg_monitor` user is a Week 4 hardening item.
- Alertmanager sends e-mail through SNS since DR-27 (#660674).
- Helm upgrades of the chart are paused since 17 Dec: one overloaded the server (DR-28).
- The chart also opens NodePorts for the config-reloader helper ports (e.g. 30566, 32451). Harmless: the security group allows only port 80.
- Data survives the nightly stop (EBS root disk). It is gone at the final destroy, which is intended.
