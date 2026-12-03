# DR-3 · Configuration from the environment; services refuse to start without JWT_SECRET

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** The services had a development JWT secret as a default in code. "No secrets in code or images" means the same image must run in local, DEV and PROD with different secrets supplied from outside.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Env variables, no default secret** (chosen) | One image everywhere; a missing secret stops the service loudly | Every environment must provide it |
| Default secret in code | Runs with no setup | A forgotten setting silently uses a known secret in PROD |
| Config baked into images | Nothing to set at runtime | Secrets inside images; one image per environment |

**Decision.** Every service reads its settings from environment variables. `JWT_SECRET` has no default: if it is missing or shorter than 32 characters, the service **stops at startup** with a clear message. Tests set their own test-only value. Local values live in git-ignored `.env` files; `.env.example` files hold placeholders only.

**Why.** One image for every environment; a missing secret fails loudly instead of running insecurely; secrets are supplied by Compose, Kubernetes Secrets or External Secrets later.

**Consequences.** Every environment must provide `JWT_SECRET`. Each service has a test proving it refuses to start without one.
