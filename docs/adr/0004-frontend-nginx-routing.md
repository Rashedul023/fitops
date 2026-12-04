# DR-4 · Frontend: unprivileged nginx serves the app and routes /api, addresses set at start

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** The browser must reach four services through one address, and the same frontend image must work locally, in Docker Compose and in Kubernetes, where the service addresses differ.

**Options.**

| Option | Public ports | Pros | Cons |
| --- | --- | --- | --- |
| **nginx proxies `/api`, addresses set at start** (chosen) | 1 | One entry point; no CORS; `/internal` hidden; one image everywhere | Routing updated when a service is added |
| Browser calls each service directly | 5 | No proxy to maintain | CORS on every service; internal endpoints reachable |
| Addresses baked into the image | 1 | Simple nginx config | One image per environment |

**Decision.** nginx (non-root, port 8080) serves the React build and routes `/api/auth` and `/api/members` to member-service, `/api/plans` and `/api/subscriptions` to membership-service, `/api/classes` to class-service and `/api/notifications` to notification-service. The addresses come from `MEMBER_SERVICE_URL` and the other three variables through nginx's template (envsubst), with defaults matching the Kubernetes service names. Any other `/api` path returns 404; `/internal` is never routed.

**Why.** One entry point, no CORS, internal endpoints stay internal, and one image runs everywhere (proved by pointing a test container at other ports with `-e`).

**Consequences.** The frontend depends on the four services at runtime; routing lives in one nginx template that must be updated if a service is added.
