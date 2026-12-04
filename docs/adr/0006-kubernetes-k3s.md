# DR-6 · Kubernetes distribution: k3s for DEV and PROD

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** DEV and PROD need the same Kubernetes. PROD is one `t3a.medium` (2 vCPU, 4 GB); EKS is not allowed.

**Options.**

| Option | Memory overhead | Pros | Cons |
| --- | --- | --- | --- |
| **k3s** (chosen) | ~500–600 MB | One-command install; ingress, metrics-server and storage built in; certified | Bundled parts hide some internals; no IRSA |
| MicroK8s | ~600–800 MB | Familiar from the observability lab | Snap auto-updates can restart it |
| kubeadm | ~0.8–1 GB | Closest to a standard cluster | Runtime, network plugin and add-ons by hand |
| EKS | – | Managed control plane | Not allowed; costly |

**Decision.** k3s, same pinned version in DEV and PROD, single node each.

**Why.** Lightest option on 4 GB; one-command install keeps the rebuild script simple; built-in metrics-server (autoscaling), storage class (PostgreSQL) and ingress (Traefik).

**Consequences.** No IRSA, so pods get AWS access another way (decided later). Single node: scaling adds pods, not machines.
