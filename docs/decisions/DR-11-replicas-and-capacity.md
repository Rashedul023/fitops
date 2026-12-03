# DR-11 · Replicas, autoscaling and the 4 GB memory budget

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** PROD must survive pod failures and deploy without downtime, on one 4 GB server that also runs Kubernetes, Flux and monitoring.

**Options.**

| Replicas | Memory (normal / peak) | Pros | Cons |
| --- | --- | --- | --- |
| **2, + autoscaling 2–3 on class-service** (chosen) | ~2.7 / ~3.6 GB | Survives a pod crash; zero-downtime deploys; shows autoscaling | Tight on 4 GB |
| 1 | ~2.3 / ~3.0 GB | Most free memory | Downtime on every restart or deploy |
| 3 | ~3.1 / ~4.0 GB | Most resilient to pod failures | Does not fit in 4 GB |

**Decision.** PROD runs about 30 pods: frontend and the four services with 2 replicas each, class-service autoscaled 2–3 on CPU 70%, one PostgreSQL and one Redis, plus monitoring, External Secrets, Flux and k3s system pods. Rolling updates use `maxUnavailable: 0`, `maxSurge: 1`, readiness on `/readyz` and a PodDisruptionBudget. Every pod has memory requests and limits; the kubelet reserves memory for the system; a 2 GB swap file is a safety net. Estimated use: ~2.7 GB normally, ~3.6 GB at peak, of ~3.7 GB usable.

**Why.** Shows zero-downtime updates, recovery and scaling within the budget.

**Consequences.** Memory is measured on Day 8; if steady use passes ~85%, trim External Secrets and Flux extras or drop two replicas to 1. Scaling adds pods only (one server). Load tests run from the laptop, not inside PROD.
