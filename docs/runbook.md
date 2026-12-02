# FitOps Runbook

How to run and operate FitOps from this repository, step by step. Each procedure lists what you need, the exact commands, and how to check it worked. New sections are added as each part of the platform is built.

## Prerequisites

### For the local run (section 0)

| Tool | Version | Check |
| --- | --- | --- |
| Git and Git Bash | any recent | `git --version` |
| Docker Desktop, running | any recent | `docker version` |
| Python | 3.12 or newer | `python --version` |
| Node.js | 22 or newer | `node --version` |

All commands are for **Git Bash on Windows**, run from the repository root unless a step says otherwise. In the examples the repository is at `/c/Users/BJIT/Desktop/fitops`; use your own path.

## 0. Run FitOps locally

PostgreSQL and Redis run in Docker Desktop; the four services and the web UI run directly on the machine. Six Git Bash windows are used:

| Window | Runs | Port |
| --- | --- | --- |
| 1 | PostgreSQL and Redis (Docker) | 5432, 6379 |
| 2 | member-service | 8001 |
| 3 | membership-service | 8002 |
| 4 | notification-service | 8004 |
| 5 | class-service | 8003 |
| 6 | frontend | 5173 |

### 0.1 Get the code (first time only)

```bash
git clone https://github.com/Rashedul023/fitops.git
cd fitops
```

### 0.2 One-time setup

**Window 1: start PostgreSQL and Redis**

```bash
docker compose -f local/deps.compose.yml up -d
docker ps
```

Check: `postgres` and `redis` show `Up`. The first start creates `members_db`, `billing_db` and `classes_db` from `local/init-databases.sql`.

**Windows 2, 3 and 4: Python services.** Run this in each service folder: `services/member-service`, `services/membership-service`, `services/notification-service`.

```bash
cd services/member-service
python -m venv .venv
source .venv/Scripts/activate
pip install -r requirements-dev.txt
cp .env.example .env
```

**Window 5: class-service**

```bash
cd services/class-service
npm ci
cp .env.example .env
```

**Window 6: frontend**

```bash
cd frontend
npm ci
```

The `.env` files hold local development settings only, including `JWT_SECRET`. They are ignored by Git and never committed. All four services must use the same `JWT_SECRET`, at least 32 characters; a service started without it stops with `JWT_SECRET is missing or shorter than 32 characters`.

### 0.3 Start FitOps

**Window 1: databases**

```bash
docker compose -f local/deps.compose.yml up -d
```

**Window 2: member-service**

```bash
cd services/member-service && source .venv/Scripts/activate
uvicorn app.main:app --port 8001 --env-file .env
```

**Window 3: membership-service**

```bash
cd services/membership-service && source .venv/Scripts/activate
uvicorn app.main:app --port 8002 --env-file .env
```

**Window 4: notification-service**

```bash
cd services/notification-service && source .venv/Scripts/activate
uvicorn app.main:app --port 8004 --env-file .env
```

**Window 5: class-service**

```bash
cd services/class-service
npm run dev
```

**Window 6: frontend**

```bash
cd frontend
npm run dev
```

### 0.4 Check it works

**All services ready** (in window 1):

```bash
for p in 8001 8002 8003 8004; do echo "$p: $(curl -s localhost:$p/readyz)"; done
```

Expected: four lines ending in `{"status":"ready"}`.

**The full member flow** at http://localhost:5173:

1. Create an account.
2. Membership: buy a plan.
3. Classes: book a class.
4. My bookings: check in to a class that is on today.
5. Notifications: the payment, booking and check-in confirmations appear within a few seconds.

### 0.5 Run the unit tests

```bash
cd services/member-service && source .venv/Scripts/activate && pytest; deactivate; cd ../..
cd services/membership-service && source .venv/Scripts/activate && pytest; deactivate; cd ../..
cd services/notification-service && source .venv/Scripts/activate && pytest; deactivate; cd ../..
cd services/class-service && npm test; cd ../..
```

Expected: every test passes. The tests need no database or Redis.

### 0.6 Stop FitOps

| To stop | Do |
| --- | --- |
| Services and frontend | `Ctrl + C` in windows 2 to 6 |
| Databases, keeping the data | `docker compose -f local/deps.compose.yml down` |
| Databases, deleting all data | `docker compose -f local/deps.compose.yml down -v` |

### 0.7 If something goes wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `python: command not found` | Python launcher only | Use `py -m venv .venv` |
| `source .venv/Scripts/activate` fails | No virtual environment in that folder | Repeat the one-time setup for that service |
| `JWT_SECRET is missing or shorter than 32 characters` | Started without `--env-file .env`, or `.env` missing | `cp .env.example .env`, then start with `--env-file .env` |
| `readyz` says `database unavailable` or `redis unavailable` | Docker Desktop or window 1 not running | Start Docker Desktop, then `docker compose -f local/deps.compose.yml up -d` |
| `address already in use` | An old copy of the service is still running | Close that window, or restart Git Bash |
| Port 5432 or 6379 already in use | Another PostgreSQL or Redis on the machine | Stop it, or change the port in `local/deps.compose.yml` |
| The UI shows "This part of FitOps is not responding" | One service is not running | Run the `readyz` check and start the missing service |

## 1. Run all of FitOps with Docker Compose

Everything runs in containers on Docker Desktop: PostgreSQL, Redis, the four services and the web UI, built from the same Dockerfiles that DEV and PROD use. Only the web UI is published, on port 8080; the services and databases are reachable only inside the compose network.

| Container | Image | Health check |
| --- | --- | --- |
| postgres | `postgres:17-alpine` | `pg_isready` over TCP |
| redis | `redis:8-alpine` | `redis-cli ping` |
| member-service, membership-service, notification-service | built from `services/<name>` | `/readyz` |
| class-service | built from `services/class-service` | `/readyz` |
| frontend | built from `frontend` | `/healthz` |

Start order is enforced by health checks: databases first, then membership-service, then class-service, then the frontend.

### 1.1 One-time setup

```bash
cp .env.example .env
# put a real secret in .env:
sed -i "s/^JWT_SECRET=.*/JWT_SECRET=$(openssl rand -hex 32)/" .env
sed -i "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(openssl rand -hex 16)/" .env
```

`.env` is git-ignored. Without `JWT_SECRET` or `POSTGRES_PASSWORD`, `docker compose` stops with an error naming the missing value.

### 1.2 Start

```bash
docker compose up -d --build
docker compose ps
```

The first build takes a few minutes. Wait until every container shows `healthy`, then open http://localhost:8080.

### 1.3 Check it works

```bash
curl -s http://localhost:8080/healthz
for s in member-service membership-service class-service notification-service; do
  docker compose ps --format '{{.Service}} {{.Health}}' $s
done
docker compose exec member-service python -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8001/version').read().decode())"
```

In the browser: sign up, choose a plan and pay, book a class, and see the booking notification. The containers run as non-root:

```bash
docker compose exec member-service id      # uid=10001(app)
docker compose exec frontend id            # uid=101(nginx)
```

### 1.4 Logs, stop and reset

```bash
docker compose logs -f class-service     # JSON logs of one service
docker compose down                      # stop; data is kept in volumes
docker compose down -v                   # stop and delete the data (fresh databases next start)
```

### 1.5 If something goes wrong

| Symptom | Fix |
| --- | --- |
| `required variable JWT_SECRET is missing` | Create `.env` (section 1.1) |
| Port 8080 already in use | Stop the other process, or change `"8080:8080"` to `"8081:8080"` in `compose.yaml` |
| A service stays `unhealthy` | `docker compose logs <service>`; most often the database was created earlier with other passwords: `docker compose down -v` and start again |
| Database users missing | The init script runs only on an empty volume: `docker compose down -v` |
| Old code after a change | `docker compose up -d --build <service>` |
