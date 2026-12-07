# FitOps Runbook

**Version:** 1.2 · **Date:** 2026-12-07 · Added section 2 (DEV VM built from code)

How to run and operate FitOps from this repository, step by step. Each procedure lists what you need, the exact commands, and how to check it worked. New sections are added as each part of the platform is built.

## Prerequisites

### For the local run (section 0)

| Tool | Version | Check |
| --- | --- | --- |
| Git and Git Bash | any recent | `git --version` |
| Docker Desktop, running | any recent | `docker version` |
| Python | 3.12 or newer | `python --version` |
| Node.js | 22 or newer | `node --version` |

### For the DEV VM (section 2)

| Tool | Version | Check |
| --- | --- | --- |
| VirtualBox | 7.x | `VBoxManage --version` |
| Vagrant | 2.4.x | `vagrant --version` |
| Free memory on the laptop | 8 GB for the VM | Quit Docker Desktop while the VM runs |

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
| Port 8080 already in use | Stop the other process, or change `"8080:8080"` to `"8082:8080"` in `compose.yaml` (8081 is Jenkins) |
| A service stays `unhealthy` | `docker compose logs <service>`; most often the database was created earlier with other passwords: `docker compose down -v` and start again |
| Database users missing | The init script runs only on an empty volume: `docker compose down -v` |
| Old code after a change | `docker compose up -d --build <service>` |

## 2. DEV VM built from code

DEV is one VirtualBox VM (Ubuntu 24.04, 4 vCPU, 8 GB, IP `192.168.56.10`) with k3s, Flux, Docker and Jenkins. It is built only from the files below; nothing is installed by hand.

| File | What it does |
| --- | --- |
| `dev/Vagrantfile` | Describes the VM; shares the repository into the VM at `/vagrant`; runs `provision.sh` on the first `vagrant up` |
| `dev/provision.sh` | Runs `setup-dev.sh --all` (so the automatic and manual builds are the same) |
| `dev/setup-dev.sh` | Installs everything in steps; `--step NAME`, `--check`, `--list`. Log: `/var/log/fitops-setup.log` in the VM |
| `dev/versions.env` | Pinned versions (k3s, Flux, kustomize, helm), Jenkins port, node IP, repository URL |
| `scripts/install-k3s-flux.sh` | Installs k3s and Flux and connects Flux to `clusters/<env>` on GitHub; PROD uses the same script |
| `clusters/dev/` | What Flux applies in DEV (read from `main` on GitHub) |

Setup steps, in order: `packages`, `docker`, `k3s` (k3s + Flux), `tools` (kustomize, helm), `jenkins`, `secrets`, `users`. Every step checks first and skips what is already installed, so the script is safe to run again.

| What | Where |
| --- | --- |
| Jenkins | http://192.168.56.10:8081 |
| FitOps (from Day 6) | http://192.168.56.10 (Traefik ingress, port 80) |
| Shell in the VM | `vagrant ssh` (from `dev/`) |

No port forwarding or tunnel is needed: the VM is on a VirtualBox host-only network that Windows reaches directly.

All `vagrant` commands run from the `dev/` folder.

### 2.1 One-time setup (local files, never committed)

**DEV secrets.** Writes five random values; nothing is printed.

```bash
cd /c/Users/BJIT/Desktop/fitops
{ echo "JWT_SECRET=$(openssl rand -hex 32)"
  for k in POSTGRES_PASSWORD MEMBERS_DB_PASSWORD BILLING_DB_PASSWORD CLASSES_DB_PASSWORD; do
    echo "$k=$(openssl rand -hex 16)"
  done
} > dev/secrets.env
cut -d= -f1 dev/secrets.env      # shows only the key names
```

**Flux deploy key** (lets Flux read the private repository, read-only):

```bash
mkdir -p dev/.secrets
ssh-keygen -t ed25519 -N "" -C "fitops-flux-dev" -f dev/.secrets/flux-deploy-key
cat dev/.secrets/flux-deploy-key.pub
```

On GitHub: repository **Settings → Deploy keys → Add deploy key**, title `flux-dev`, paste the `ssh-ed25519 …` line, leave **Allow write access** unticked.

Check that the secrets are ignored by Git:

```bash
git check-ignore -v dev/secrets.env dev/.secrets/flux-deploy-key
```

Download the Ubuntu box once (about 1 GB):

```bash
vagrant box add bento/ubuntu-24.04 --provider virtualbox
```

### 2.2 Build the VM (automatic)

```bash
cd dev
vagrant up
```

The first build takes about 20 minutes and ends with a check table. Every line should show `OK`.

Jenkins, first login: get the password, then open http://192.168.56.10:8081, choose **Install suggested plugins** and create the admin user.

```bash
vagrant ssh -c "sudo cat /var/lib/jenkins/secrets/initialAdminPassword"
```

### 2.3 Build the VM by hand (if automatic provisioning fails)

```bash
cd dev
vagrant up --no-provision
vagrant ssh
sudo bash /vagrant/dev/setup-dev.sh            # all steps, then the check table
```

### 2.4 Check it works

Inside the VM (`vagrant ssh`):

```bash
sudo bash /vagrant/dev/setup-dev.sh --check
kubectl get nodes -o wide                        # fitops-dev Ready, 192.168.56.10
flux get sources git                             # fitops          True
flux get kustomizations                          # fitops-cluster  True
kubectl get ns fitops-dev --show-labels          # created by Flux from Git
```

| Check line | Expected |
| --- | --- |
| docker, k3s, flux, kustomize, helm, java | `OK` with the pinned version |
| node | `OK`, `Ready`, `ip=192.168.56.10` |
| flux-sync | `OK`, `True` (needs `clusters/dev` on `main`) |
| jenkins | `OK`, `active`, HTTP 200 |
| secrets | `OK`, `fitops-dev/fitops-secrets present` |

The ports line shows `:6443` and `:8081`. Port 80 is opened by k3s through firewall rules, so it does not appear in this list.

### 2.5 Daily use

| Task | Command (from `dev/`) | Time |
| --- | --- | --- |
| Stop the VM at the end of the day | `vagrant halt` | seconds |
| Start it again | `vagrant up` (no reinstall; k3s, Flux and Jenkins start by themselves) | about 1 minute |
| Shell in the VM | `vagrant ssh` | |
| Re-run the setup on a running VM | `vagrant provision` (installed steps are skipped) | a few minutes |
| Repair one part | in the VM: `sudo bash /vagrant/dev/setup-dev.sh --step <name>` | |
| See the steps | in the VM: `sudo bash /vagrant/dev/setup-dev.sh --list` | |
| Force Flux to sync now | in the VM: `flux reconcile kustomization fitops-cluster --with-source -n flux-system` | seconds |

### 2.6 Rebuild DEV from scratch

```bash
cd dev
vagrant destroy -f
time vagrant up
```

Measured on 7 Dec 2026: about <mm:ss>, no manual step. After a rebuild, Jenkins asks for the first-login setup again (section 2.2).

### 2.7 Change a version

Edit the value in `dev/versions.env`, then in the VM run only that step, for example:

```bash
sudo bash /vagrant/dev/setup-dev.sh --step tools
```

### 2.8 If something goes wrong

Read the log first: `sudo tail -50 /var/log/fitops-setup.log` (inside the VM).

| Symptom | Cause | Fix |
| --- | --- | --- |
| `flux install` fails: `source-controller: deployment not ready` | Flux images still downloading on the first run | Wait until `kubectl -n flux-system get pods` shows all `Running`, then `vagrant provision` |
| `secrets MISS` in the check | `dev/secrets.env` does not exist | Create it (section 2.1), then `sudo bash /vagrant/dev/setup-dev.sh --step secrets` |
| `flux-sync False … path not found` | `clusters/dev` is not on `main` yet | Merge the PR, then `flux reconcile kustomization fitops-cluster --with-source -n flux-system` |
| `flux-sync False … authentication required` | Deploy key missing on GitHub | Add it (section 2.1), then `--step k3s` |
| `connection to the server 127.0.0.1:6443 was refused` | k3s is starting (just after boot) | Wait 30 seconds; check `sudo systemctl status k3s` |
| `node NotReady` for a few seconds | Slow disk while the VM is busy | Wait and check again; keep the VM on the SSD if possible |
| `Could not get lock /var/lib/dpkg/lock` | Ubuntu updates itself on the first boot | The script waits up to 10 minutes; else `--step packages` |
| `$'\r': command not found` | A script saved with Windows line endings | Restore it from Git (`.gitattributes` keeps LF) |
| `NODE_IP … not on any network interface` | Host-only network not up | `vagrant reload`, then `--step k3s` |
| Host-only network error from VirtualBox | Network adapter problem on Windows | Uncomment the two `forwarded_port` lines in `dev/Vagrantfile`, `vagrant reload`, use `localhost:8081` |
| Jenkins page does not open | Jenkins still starting | Wait 1–2 minutes; `sudo journalctl -u jenkins -n 50` |
| `time` in Command Prompt asks for a new time | `time` is a Windows command there | Use Git Bash for all commands |
| Laptop very slow | Docker Desktop and the VM both running | Quit Docker Desktop |