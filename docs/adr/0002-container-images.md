# DR-2 · Container images: small bases, non-root, no HIGH/CRITICAL findings

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** Five images must be small, secure and pass a Trivy gate with no HIGH or CRITICAL findings, and must run under Kubernetes Pod Security "restricted" later.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Slim / Alpine + non-root** (chosen) | Small; no HIGH/CRITICAL findings; shell kept for debugging; passes Pod Security | Rebuild when new findings appear |
| Full images (`python:3.13`, `node:24`) | Every tool available | Hundreds of MB larger; many findings; root by default |
| Distroless | Smallest, fewest findings | No shell for debugging; harder health checks |

**Decision.**
- Python services: `python:3.13-slim`. class-service: `node:24-alpine`. frontend: multi-stage, built on `node:24-alpine`, served by `nginxinc/nginx-unprivileged:stable-alpine`.
- OS packages upgraded at build; production dependencies only; `.dockerignore` keeps tests, `.env` and local files out.
- Services run as user `app`, **UID 10001**; nginx runs as **UID 101**. Numeric `USER` so Kubernetes can verify `runAsNonRoot`.
- npm, npx, corepack and yarn removed from the class-service image: not needed at runtime and the source of findings.
- `APP_VERSION` passed as a build argument, shown by `/version`.

**Why.** Small attack surface and fast pulls, while keeping a shell for debugging. A fixed high UID avoids clashing with host users and passes Pod Security checks.

**Consequences.** No package manager inside the Node image, so nothing can be installed at runtime. Base images must be rebuilt when Trivy reports new findings.
