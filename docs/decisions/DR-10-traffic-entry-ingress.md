# DR-10 · Traffic entry: Traefik ingress on port 80, no AWS load balancer

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** Members need one address in DEV and PROD. AWS load balancers are not allowed.

**Options.**

| Option | Members use | Pros | Cons |
| --- | --- | --- | --- |
| **Traefik ingress in front of nginx** (chosen) | `http://<ip>` | Comes with k3s; port 80 only; edge metrics for the SLO; same in DEV and PROD | Two proxies in a row |
| Ingress does all the routing | `http://<ip>` | Textbook Kubernetes design | Routing in two places (nginx locally, ingress in clusters) |
| No ingress | `http://<ip>` | Saves ~50–80 MB | No single entry point or edge metrics |
| NodePort | `http://<ip>:30080` | Simple | Extra open port; DEV differs from PROD |
| AWS load balancer | `http://<lb-dns>` | Managed | Not allowed |

**Decision.** k3s ServiceLB opens port 80 on the node; Traefik (built into k3s) routes `/` to the frontend; nginx routes `/api` (DR-4). The same `ingress.yaml` is used in DEV and PROD. No AWS load balancer, no NodePort.

**Why.** Free with k3s; port 80 is the only entry; Traefik request metrics measure what members experience (SLO); one routing configuration everywhere.

**Consequences.** Two proxies in a row (Traefik, nginx); accepted for consistency and for Traefik's request metrics. Fallback if PROD memory is tight: start k3s with `--disable traefik` and expose the frontend Service as `type: LoadBalancer` on port 80 (ServiceLB), measuring the SLO from the services' own metrics.
