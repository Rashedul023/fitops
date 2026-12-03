# DR-5 · Local run: Docker Compose on Docker Desktop

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** FitOps must run completely on my machine for Checkpoint 1, from the same Dockerfiles DEV and PROD will use.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Docker Compose** (chosen) | One command; real images; start order by health checks; only port 8080 public | Local only; clusters use Kubernetes manifests |
| Separate `docker run` commands | No extra file | Manual network, ports and start order; easy mistakes |
| Local Kubernetes (kind, k3d) | Closer to PROD | Heavier and slower; duplicates DEV |

**Decision.** One `compose.yaml` at the repository root runs PostgreSQL, Redis, the four services and the frontend. Only the frontend is published (port 8080). Start order follows health checks: databases, then membership-service, then class-service, then frontend. `JWT_SECRET` and `POSTGRES_PASSWORD` come from a git-ignored `.env`; compose stops if they are missing. Data is kept in named volumes. Kept simple: no extra hardening options in compose; that belongs to the Kubernetes security context.

**Why.** One command, the real images, the same "only the entry point is public" shape as the clusters.

**Consequences.** Compose is for local use only; DEV and PROD use Kubernetes manifests. The database user passwords for local use come from `local/init-databases.sql`.
