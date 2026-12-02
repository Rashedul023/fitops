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
