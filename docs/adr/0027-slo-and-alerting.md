# DR-27 · SLO and alerts: 99 % / p95 500 ms, Prometheus rules, e-mail through SNS

**Status:** Accepted · Thu 17 Dec 2026 · Tasks #660674, #660675 (story #660671). Replaces the 99.5 % / 250 ms shown on the dashboards in DR-26. Builds the Prometheus → Alertmanager → SNS part of DR-13.

**Problem.** The client must know about a problem before members complain. That needs a clear target (SLO), rules that fire when the target is at risk, and a message that reaches a person, without new open ports, new secrets or new cost.

**SLO (rolling window up to 3 days, because Prometheus keeps 3 days; DR-13 and `architecture.md` said 7 days, and this replaces that):**

| SLI | Objective | Measured from |
| --- | --- | --- |
| Availability: API requests answered without a 5xx | **99 %** (error budget 1 %) | `http_requests_total` of the 4 API services |
| Latency: p95 of API requests | **under 500 ms** (= 95 % under 500 ms) | `http_request_duration_seconds` histogram; sign-up and login (`/api/auth/*`) left out, because their password hashing (scrypt) is slow on purpose |

Health checks and `/metrics` are not counted (the services skip them). The edge (Traefik) availability is shown on the SLO dashboard for comparison.

**Options: how to notify**

| Option | Pros | Cons |
| --- | --- | --- |
| **Alertmanager SNS receiver → SNS topic → e-mail** (chosen) | Topic and e-mail subscription already exist (bootstrap); no password or key: the server's IAM role may `sns:Publish` to this one topic; no cost at this volume | E-mail only; plain text; the subject is limited to 100 characters |
| Alertmanager SMTP (e.g. Gmail) | HTML e-mails | Needs an SMTP password in the cluster; another secret to manage |
| Slack / Teams webhook | Fast, team-visible | The webhook URL is a secret; no workspace for this project |
| CloudWatch alarms | AWS-native | Metrics would have to be shipped to CloudWatch (agent, cost); duplicates Prometheus |

**Options: what fires**

| Option | Pros | Cons |
| --- | --- | --- |
| **Multi-window burn-rate alerts on the error budget + direct "down" alerts** (chosen) | Pages for real user impact, ignores one stray error; "down" alerts fire within ~2 min even with no traffic | More rules to explain |
| A simple "error rate > 1 % for 5 min" | Easy | Noisy at low traffic (1 failure of 10 requests = 10 %), and slow for big outages |

**Decision.**
- Rules are a `PrometheusRule` in Git: `monitoring/prod/config/alert-rules.yaml` (applied by the `monitoring-config` Kustomization). Every FitOps alert carries `namespace="fitops-prod"`.
- The e-mail route is an **`AlertmanagerConfig`** object in `fitops-prod` (`monitoring/prod/config/alertmanager-config.yaml`), not Helm values, because Helm upgrades of the chart are paused (DR-28). The Prometheus Operator merges it into the running Alertmanager within about a minute, with no restart. It only receives alerts labelled `namespace="fitops-prod"`; everything else keeps going to the chart's `null` receiver.
- **Critical** (members affected now):
  - `FitOpsServiceUnavailable`: a Deployment has 0 available pods for 1 min.
  - `FitOpsPostgresDown`, `FitOpsRedisDown`: 1 min.
  - `FitOpsErrorBudgetFastBurn`: errors above 14.4 × budget (14.4 %) over 1 h **and** 5 min.
  - `FitOpsNodeMemoryCritical`: under 150 MiB available.
- **Warning** (look today):
  - `FitOpsErrorBudgetSlowBurn`: 6 × over 6 h and 30 min.
  - `FitOpsLatencyHigh`: p95 above 500 ms for 10 min.
  - `FitOpsNodeMemoryLow`: under 250 MiB.
  - `FitOpsRedisMemoryHigh`, `FitOpsNotificationConsumerDown`, `FitOpsEventsNotPublished`, `FitOpsMetricsDown`.
- SLO alerts need at least about 6 requests in 5 min, so one failure in a quiet minute is not a page. A real outage with no traffic is caught by the "down" alerts.
- The chart's default rules stay, such as crash-looping pods, full disk, and Kubernetes components. Only those about `fitops-prod` (for example `KubePodCrashLooping` of a FitOps pod) are e-mailed; the others are visible in Alertmanager without e-mail. `NodeMemoryHighUtilization` (> 90 % used) is not e-mailed: on this 4 GB server about 88 % is normal, and the FitOps memory alerts measure what matters (MiB left before eviction).
- **Alertmanager:**
  - FitOps alerts with severity critical or warning go to the `sns-email` receiver; `Watchdog`, `InfoInhibitor` and `severity=info` don't.
  - Alerts are grouped by alert and service, with resolved messages on.
  - Timing: group_wait 30 s, group_interval 3 min, repeat every 6 h.
  - A critical alert hides the warning of the same alert; "service unavailable" hides that service's error and latency alerts.
- **Credentials:**
  - None in Git or in the cluster. Alertmanager signs the SNS call with the node role through IMDSv2; the `PublishAlerts` statement in `role-node` (Day 7) only allows `sns:Publish` on `trainee-30251-fitops-sns-alerts`.
  - The topic ARN is in Git. It names the account ID, which is not a secret.
- **Proof (#660675):** stop notification-service, receive the FIRING e-mail, restore it, and receive the RESOLVED e-mail.

**Consequences.**
- About 2–3 minutes from failure to e-mail: 1 min `for`, up to 30 s scrape and 30 s evaluation, 30 s `group_wait`, plus SNS.
- No alerts while the server is stopped (19:30–07:45). If the whole server dies, Alertmanager dies with it. DR-13 covers that case with checks outside the server (CloudWatch alarms and a probe); they are not part of this task and are tracked separately.
- DR-13 also plans logs in CloudWatch (7 days) and a small DEV copy of the monitoring; not part of this task either (see DR-26 for DEV).
- E-mails come from "AWS Notifications"; each one has an unsubscribe link, so don't click it.
- Changing a rule or a threshold is a PR, like any other change.
