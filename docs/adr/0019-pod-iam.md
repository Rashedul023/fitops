# DR-19 · AWS access for pods through the node role (IMDSv2), for now

**Status:** Accepted · Fri 11 Dec 2026 · Replaces the "role-secrets" idea in TSD v1.0 · To revisit in Week 3

**Problem.** External Secrets (and later the backup job) run as pods and need AWS access. No access key may be stored in the cluster. When PROD was built (8–10 Dec), the academy boundary did not allow `sts:AssumeRole`, so the planned separate role `role-secrets` could not be used.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **The EC2 node role, read through IMDSv2 with hop limit 2** (chosen for now) | No keys; credentials rotate automatically; worked within the boundary at the time | Every pod on the node can reach the node role, including the parameters and buckets |
| A separate role-secrets assumed by External Secrets | Least privilege: only External Secrets can read the parameters | Needed `sts:AssumeRole`, not allowed until 9 Dec |
| IRSA / EKS Pod Identity | Per-pod roles | EKS only; k3s would need its own OIDC setup |
| Access keys in a Secret | Simple | A long-lived key in the cluster; against the security rules |

**Decision.** One node role `trainee-30251-fitops-role-node`, allowed only my own paths: `parameter/trainee-30251/fitops/*`, `repository/trainee-30251-fitops-ecr-*`, my log groups, buckets and topic. The instance uses IMDSv2 only (`http_tokens = required`) with hop limit 2, so External Secrets in a pod can reach it.

**Why.** It was the only key-free option the academy permissions allowed when PROD was built.

**Consequences.** Any pod on the node could use the node role; its small scope is the only control. Since 9 Dec I may assume my own `trainee-30251-*` roles, so in Week 3 (4.3.1 hardening) I will move the parameter access to a separate secrets role assumed by External Secrets, and block `169.254.169.254` for the app pods with a NetworkPolicy. This DR is then superseded.
