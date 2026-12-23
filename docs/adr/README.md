# Decision records

One file per decision: problem, options, decision, why, consequences. New records are added as the project goes; a changed decision gets a new record that replaces the old one.

| # | Decision | Status |
| --- | --- | --- |
| [DR-1](0001-application-and-services.md) | Application: FitOps, own code, four services | Accepted |
| [DR-2](0002-container-images.md) | Container images: small bases, non-root, no HIGH/CRITICAL findings | Accepted |
| [DR-3](0003-config-and-secrets.md) | Configuration from the environment; no start without JWT_SECRET | Accepted |
| [DR-4](0004-frontend-nginx-routing.md) | Frontend: unprivileged nginx routes /api, addresses set at start | Accepted |
| [DR-5](0005-local-docker-compose.md) | Local run with Docker Compose | Accepted |
| [DR-6](0006-kubernetes-k3s.md) | k3s for DEV and PROD | Accepted |
| [DR-7](0007-dev-environment.md) | DEV: Vagrant VM with an automatic and a manual install script | Accepted |
| [DR-8](0008-delivery-jenkins-flux.md) | Jenkins for CI, Flux for GitOps | Accepted |
| [DR-9](0009-manifests-kustomize.md) | Kustomize for FitOps; Helm only for add-ons | Accepted |
| [DR-10](0010-traffic-entry-ingress.md) | Traefik ingress on port 80, no AWS load balancer | Accepted |
| [DR-11](0011-replicas-and-capacity.md) | Replicas, autoscaling and the 4 GB memory budget | Accepted |
| [DR-12](0012-messaging-redis-streams.md) | Messaging with Redis Streams | Accepted |
| [DR-13](0013-monitoring-placement.md) | Monitoring inside PROD, plus CloudWatch and a probe | Accepted |
| [DR-14](0014-terraform-state.md) | Terraform: two stacks, S3 state with native locking | Accepted |
| [DR-15](0015-network-public-ip.md) | Network without NAT gateway or Elastic IP | Accepted |
| [DR-16](0016-dev-images.md) | DEV images built inside the VM until Jenkins (Week 3) | Replaced by DR-25 |
| [DR-17](0017-prod-secrets.md) | PROD secrets in Parameter Store, synced by External Secrets | Accepted |
| [DR-18](0018-admin-access-ssm.md) | Admin access to PROD through SSM Session Manager | Accepted |
| [DR-19](0019-pod-iam.md) | AWS access for pods through the node role (IMDSv2), for now | Accepted |
| [DR-20](0020-cpu-credits.md) | Unlimited CPU credits for the PROD server | Accepted |
| [DR-21](0021-ecr-pull-secret.md) | ECR login for k3s with a refreshed pull Secret | Accepted |
| [DR-22](0022-rebuild-without-database.md) | A full PROD rebuild comes back without the database (until Week 4) | Superseded by DR-32 |
| [DR-23](0023-ci-aws-access.md) | Jenkins reaches AWS through a CI user that can only assume role-ci | Accepted |
| [DR-24](0024-trivy-gate.md) | Trivy gate: block HIGH/CRITICAL findings that have a fix | Accepted |
| [DR-25](0025-release-by-digest-through-git.md) | Releases: one image, pinned by digest in Git, DEV then PROD after approval | Accepted |
| [DR-26](0026-monitoring-on-the-prod-server.md) | Monitoring: kube-prometheus-stack on the PROD server, UIs only through SSM | Accepted |
| [DR-27](0027-slo-and-alerting.md) | SLO and alerts: 99 % / p95 500 ms, Prometheus rules, e-mail through SNS | Accepted |
| [DR-28](0028-pause-helm-upgrades-of-monitoring.md) | Pause Helm upgrades of the monitoring chart; change monitoring without Helm | Accepted, operated as in DR-34 |
| [DR-29](0029-ci-tool-jenkins.md) | CI tool: Jenkins | Accepted |
| [DR-30](0030-backups.md) | Backups: pg_dump to S3 plus a daily disk snapshot | Accepted; the snapshot is off (academy policy denies it, update 18 Dec) |
| [DR-31](0031-daily-report-pipeline.md) | Daily report: incremental export from PROD, medallion job in Databricks | Accepted |
| [DR-32](0032-restore-if-empty.md) | Restore-if-empty inside PostgreSQL's first start | Accepted |
| [DR-33](0033-network-policies.md) | Network policies: default deny, app paths only, metadata only for AWS users | Accepted |
| [DR-34](0034-monitoring-back-on-prod.md) | Monitoring back on PROD: scale the installed parts up one at a time, Grafana only when needed | Accepted |
| [DR-35](0035-start-stop-schedule.md) | PROD runs only on working days, 07:45 to 19:30 (EventBridge Scheduler) | Accepted |
| [DR-36](0036-repository-standards.md) | Repository standards: one branch per Redmine task, merge commits, no rewritten history | Accepted |
