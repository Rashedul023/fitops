# FitOps: Gym & Fitness Management

Members sign up, buy a membership plan, book fitness classes, check in, and get notifications.
The application is deliberately small: it is the product a DevOps platform is built around.

Source: own code (written with AI assistance), no open-source application reused.

## Repository layout

```
fitops/
├── frontend/                 React + Vite web UI
├── services/
│   ├── member-service/       Python / FastAPI   (metrics.json lists its metrics)
│   ├── membership-service/   Python / FastAPI
│   ├── class-service/        Node.js / Express
│   └── notification-service/ Python / FastAPI
├── docs/
│   ├── srs.md                requirements and scope
│   ├── assumptions.md        Day 1 assumptions
│   ├── wbs.xlsx              work breakdown, week summary, Day 1 Redmine entries
│   ├── redmine-guide.md      how tickets are created and kept current
│   ├── runbook.md            build, run and recover the platform (filled in as it is built)
│   └── architecture-v1-draft.png
└── local/                    PostgreSQL + Redis for local development only
```

## Services

| Service | Language | Port | Data | Job |
|---|---|---|---|---|
| `frontend` | React 19 + Vite | 5173 (dev) | – | Web UI |
| `member-service` | Python / FastAPI | 8001 | PostgreSQL `members_db` | Sign up, log in (JWT), profile |
| `membership-service` | Python / FastAPI | 8002 | PostgreSQL `billing_db` | Plans, subscriptions, demo payments |
| `class-service` | Node.js / Express | 8003 | PostgreSQL `classes_db` + Redis cache | Schedule, bookings, check-in |
| `notification-service` | Python / FastAPI | 8004 | Redis stream + lists | Background worker: sends notifications |

```
Browser → frontend → /api/auth, /api/members      → member-service       → members_db
                   → /api/plans, /api/subscriptions → membership-service  → billing_db
                   → /api/classes                  → class-service        → classes_db
                                                        │  └─ HTTP: active plan? → membership-service (/internal)
                                                        └─ XADD fitops-events → Redis → notification-service
                   → /api/notifications            → notification-service
```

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
