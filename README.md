# FitOps: Gym & Fitness Management

Members sign up, buy a membership plan, book fitness classes, check in, and get notifications.
The application is deliberately small: it is the product a DevOps platform is built around.

Source: own code (written with AI assistance), no open-source application reused.

## Repository layout

```
fitops/
├── frontend/                 React + Vite web UI
├── services/                 member-, membership-, notification-service (Python / FastAPI), class-service (Node.js / Express)
├── tools/                    exporter (daily export), generator (realistic gym activity)
├── deploy/                   Kubernetes: base/ and overlays/{dev,prod}/, read by Flux
├── clusters/{dev,prod}/      Flux entry points
├── platform/prod/            External Secrets Operator
├── monitoring/prod/          kube-prometheus-stack, alert rules, dashboards
├── infra/terraform/          bootstrap/ (kept) and prod/ (destroyable)
├── dev/                      DEV VM (Vagrant), Jenkins as code
├── ci/ + Jenkinsfile         pipeline steps
├── databricks/               daily report job and dashboard
├── local/ + compose.yaml     local runs
├── scripts/                  install, PROD shell, URL, UIs, checks
└── docs/                     the documents below
```

## Documents

| Document | What it is for |
| --- | --- |
| [Business Requirements](docs/01-brd.md) | What the business needs and how it is measured |
| [Technical Specification](docs/04-technical-specification.md) | The platform as built (version 2.0) |
| [Architecture](docs/architecture.md) | The picture first: how it fits together and why |
| [Runbook](docs/06-runbook.md) | Daily operation, fixes, releases, rebuild, handover |
| [Recovery Plan](docs/07-recovery-plan.md) and [Test Report](docs/08-recovery-test-report.md) | What can fail, how it comes back, measured times |
| [Security Review](docs/09-security-review.md) | Scans, IAM and network review, decisions |
| [Cost Report](docs/05-cost-report.md) | The bill now and per month |
| [Release Declaration](docs/10-release-declaration.md) | What v1.0-final is, its digests and the proof |
| [Decision records](docs/adr/README.md) | DR-1 to DR-36: options, pros and cons, why |
| [Contributing](CONTRIBUTING.md) | Branches, commits, pull requests |

## Services

| Service | Language | Port | Data | Job |
|---|---|---|---|---|
| `frontend` | React 19 + Vite | 5173 (dev) | – | Web UI |
| `member-service` | Python / FastAPI | 8001 | PostgreSQL `members_db` | Sign up, log in (JWT), profile |
| `membership-service` | Python / FastAPI | 8002 | PostgreSQL `billing_db` | Plans, subscriptions, demo payments |
| `class-service` | Node.js / Express | 8003 | PostgreSQL `classes_db` + Redis cache | Schedule, bookings, check-in |
| `notification-service` | Python / FastAPI | 8004 | Redis stream + lists | Background worker: sends notifications |

```mermaid
flowchart TB
  user(["Member · web browser"])
  ui["frontend<br/>React UI · nginx routes /api"]

  memberSvc["member-service<br/>FastAPI<br/>sign up, log in, profile"]
  classSvc["class-service<br/>Express<br/>schedule, bookings, check-in"]
  planSvc["membership-service<br/>FastAPI<br/>plans, subscriptions, payments"]
  notifySvc["notification-service<br/>FastAPI · background worker"]

  mdb[("PostgreSQL<br/>members_db")]
  cdb[("PostgreSQL<br/>classes_db")]
  cache[("Redis cache")]
  bdb[("PostgreSQL<br/>billing_db")]
  stream[["Redis stream<br/>fitops-events"]]
  lists[("Redis<br/>notification lists")]

  user -->|HTTP| ui
  ui -->|"/api/auth, /api/members"| memberSvc
  ui -->|"/api/classes"| classSvc
  ui -->|"/api/plans, /api/subscriptions"| planSvc
  ui -->|"/api/notifications"| notifySvc

  classSvc -->|"active plan?<br/>/internal, not public"| planSvc

  memberSvc --> mdb
  classSvc --> cdb
  classSvc --> cache
  planSvc --> bdb

  classSvc -.->|"booking.created<br/>.cancelled · .attended"| stream
  planSvc -.->|"payment.succeeded"| stream
  stream -.->|"consumer group<br/>ack after processing"| notifySvc
  notifySvc --> lists
```

Solid arrows are requests; dotted arrows are events. Every API call carries the JWT from `member-service`; each service checks it with the shared secret.

- **Own data per service:** one PostgreSQL server, a separate database and user for each service.
- **Direct call:** class-service asks membership-service `GET /internal/members/{id}/active` before booking.
  `/internal/*` is never routed from outside, so the public cannot call it.
- **Background job:** class-service and membership-service publish events to the Redis stream
  `fitops-events`; notification-service reads them through a consumer group and acknowledges
  each one only after it is processed.

## Every service provides

| Endpoint | Purpose |
|---|---|
| `GET /healthz` | Liveness: the process is up |
| `GET /readyz` | Readiness: its database (or Redis for notification-service) answers; 503 if not |
| `GET /metrics` | Prometheus metrics: each service's `metrics.json` lists them, with example queries |
| `GET /version` | Service name and `APP_VERSION` |

Plus: JSON logs on stdout, all config from environment variables, graceful shutdown on SIGTERM,
automatic reconnect to PostgreSQL and Redis, tables created on startup (`CREATE ... IF NOT EXISTS`).

## API

| Method | Path | Auth | Service |
|---|---|---|---|
| POST | `/api/auth/register` | – | member |
| POST | `/api/auth/login` | – | member |
| GET | `/api/members/me` | token | member |
| GET | `/api/plans` | – | membership |
| POST | `/api/subscriptions` `{ "plan_id": 1 }` | token | membership |
| GET | `/api/subscriptions/me` | token | membership |
| GET | `/internal/members/{id}/active` | internal only | membership |
| GET | `/api/classes/sessions` | – | class |
| POST | `/api/classes/sessions/{id}/book` | token | class |
| GET | `/api/classes/bookings/me` | token | class |
| POST | `/api/classes/bookings/{id}/cancel` | token | class |
| POST | `/api/classes/bookings/{id}/check-in` | token | class |
| GET | `/api/notifications/me` | token | notification |

Booking rules: an active plan is required; the session row is locked (`SELECT ... FOR UPDATE`)
while capacity is checked, so a class can never be overbooked; one live booking per member per
session; check-in only on the day of the class.

## Environment variables

| Variable | Used by | Example |
|---|---|---|
| `DATABASE_URL` | member, membership, class | `postgresql://members_user:...@localhost:5432/members_db` |
| `REDIS_URL` | membership, class, notification | `redis://localhost:6379/0` |
| `JWT_SECRET` | all four (must be the same, 32+ characters) | from a Secret |
| `MEMBERSHIP_URL` | class | `http://localhost:8002` |
| `GYM_TIMEZONE` | class | `Asia/Dhaka` |
| `SERVICE_NAME`, `APP_VERSION`, `LOG_LEVEL` | all | `member-service`, `3f9c2ab`, `INFO` |

Each service has a `.env.example`. Copy it to `.env` for local runs; `.env` is git-ignored.

## Run locally

Needs Python 3.12+, Node.js 22+, PostgreSQL and Redis.

**1. PostgreSQL and Redis.** Either install them, or run only these two in containers:

```bash
docker compose -f local/deps.compose.yml up -d
```

If you installed PostgreSQL yourself, create the databases once:

```bash
psql -U postgres -f local/init-databases.sql
```

**2. Python services** (repeat for `member-service` 8001, `membership-service` 8002, `notification-service` 8004):

```bash
cd services/member-service
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt
cp .env.example .env               # Windows: copy .env.example .env
uvicorn app.main:app --port 8001 --env-file .env --reload
```

**3. class-service**

```bash
cd services/class-service
npm ci
cp .env.example .env
npm run dev
```

**4. frontend**

```bash
cd frontend
npm ci
npm run dev                        # open http://localhost:5173
```

Try it: sign up → Membership → buy a plan → Classes → book → Notifications shows the confirmation.

## Tests

```bash
cd services/member-service && pytest          # same for the other Python services
cd services/class-service && npm test
cd frontend && npm run build
```

Unit tests need no database, so the pipeline can run them before anything is deployed.

## Dependency security

Every dependency is pinned to an exact version, and `package-lock.json` is committed.
Checked on 1 Dec 2026:

| Component | Tool | Result |
|---|---|---|
| member, membership, notification | `pip-audit -r requirements-dev.txt` | No known vulnerabilities |
| class-service, frontend | `npm audit` | 0 vulnerabilities |

Trivy will scan the container images (base OS packages included) once Dockerfiles exist.

## Known trade-offs

- Events are published straight to Redis. If Redis is down at that moment, the booking or payment
  still succeeds but that one notification is lost (logged and counted in
  `fitops_events_publish_failed_total`). A transactional outbox would close this gap.
- Payments are simulated (`card-demo`); no payment provider is called.
- One PostgreSQL server holds three databases to save memory on a single node. Each service
  still has its own database and user.
