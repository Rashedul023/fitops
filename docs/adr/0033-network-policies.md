# DR-33 · Network policies: default deny, allow only the app's paths, metadata only for AWS users

**Status:** Accepted · Wed 23 Dec 2026 · Task #660692 · Adds to TSD 8 (security)

**Problem.** Inside the cluster every pod could reach every other pod and the internet, including the instance metadata endpoint (169.254.169.254). A bug or a compromised container in any service could read the database directly, talk to Redis, or ask the metadata endpoint for the server's AWS role. IMDSv2 with hop limit 2 is already required (the pods that use AWS roles need hop 2), so the hop limit alone does not keep the other pods away from the metadata.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Kubernetes NetworkPolicies: default deny, then one policy per component** (chosen) | Built into k3s (kube-router), no new software; in Git and reviewed like code; same base rules in DEV and PROD, so DEV shows a broken path first | Every new path must be added on purpose; hard to see without a test (scripts/netpol-check.sh) |
| Hop limit 1 for the metadata | One Terraform line | Breaks every pod that needs AWS (backup, restore, export, fetch-backup): they all use the node role through the metadata |
| Only the security group | Already in place | Controls traffic into the server, not between pods or from pods to the metadata |

**Decision.** `deploy/base/network-policies.yaml` (DEV and PROD): `default-deny` for ingress and egress, DNS to CoreDNS, Prometheus from the `monitoring` namespace to the metrics ports, and the app paths: Traefik to frontend; frontend to the four services; member, membership and class to PostgreSQL; membership, class and notification to Redis; class to membership. `deploy/overlays/prod/network-policies-prod.yaml` (PROD): the jobs and exporters that read PostgreSQL or Redis, the generator to the frontend, and `aws-access`: only postgres (init container `fetch-backup`), postgres-backup, restore-test and daily-export may reach 169.254.169.254:80 and HTTPS outside private address ranges. Pod Security `restricted` stays enforced on the namespace (TSD 8.1); IMDSv2 required with hop limit 2 stays in Terraform.

**Why.** The smallest change that closes the open paths without breaking the jobs that need AWS. The rules sit next to the app in Git, and the check script shows blocked and allowed connections on demand.

**Consequences.** A new service, job or connection needs a policy change in the same PR, or it is blocked (seen as "Connection refused" or a timeout). `scripts/netpol-check.sh <namespace>` must show every result as expected after a change. kubelet health probes from the node are not affected. A new pod is let through a moment after it starts (the controller first adds its address), so a job that connects in its first second must wait for its target: the backup dump waits for `pg_isready` (found on 23 Dec: the first backup under the rules was refused).
