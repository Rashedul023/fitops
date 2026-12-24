# FitOps Runbook

**Version:** 2.0 · **Date:** 2026-12-23 · Final version for handover: quick reference, 4.19 network policies, 4.20 daily operation, 4.21 security and cost checks, 4.22 demo day and handover; 4.12 and 4.13 updated for DR-34 (monitoring back, Grafana only when needed); 4.9, 4.14 and 4.15 updated. 1.9: Added 4.18 (restore test, restore-if-empty); 4.9 and 4.15 updated. 1.8: Added 4.17 (daily export and business report). 1.7: added 4.15 and 4.16 (backups, CloudWatch and the outside probe). 1.6: Added 4.13 (SLO, alerts, alert drill, paused Helm upgrades); 4.12: KUBECONFIG for flux. 1.5: added 4.11 (releases) and 4.12 (monitoring)

How to run and operate FitOps from this repository, step by step. Each procedure lists what you need, the exact commands, and how to check it worked. It is written so that another engineer can run the platform without me.

## Quick reference

| I need to… | Go to |
| --- | --- |
| Check PROD in the morning and evening | 4.20 |
| Open a shell on PROD | 4.6 (`bash scripts/prod-shell.sh`, then `sudo -i`, `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`) |
| Find the PROD address | `bash scripts/prod-url.sh` (it changes at every start, DR-15) |
| Release a change, roll back | 4.11 |
| Work late, skip a holiday, start or stop by hand | 4.7 |
| See dashboards, check alerts | 4.12, 4.13 |
| An alert e-mail arrived | 4.13 (table "First thing to do"), then 4.14 |
| A job failed (backup, restore test, export, generator) | 4.15, 4.18, 4.17, 4.8 |
| Add a new service, job or connection | 4.19 (network policy in the same PR) |
| Restore data, rebuild PROD | 4.15, 4.18, 4.9; Recovery Plan (`07-recovery-plan.md`) |
| Run the security review or the cost check again | 4.21 |
| Demo day, handover, destroy | 4.22 |
| Why something is built this way | decision records `docs/adr/README.md` (DR-1 to DR-36) |

| Every working day (Dhaka) | What happens by itself |
| --- | --- |
| 07:45 | PROD starts (DR-35); FitOps answers 2 to 4 min later |
| 08:00 to 19:25 | Outside probe every 5 min (4.16) |
| 09:00 to 18:00, hourly | Data generator (4.8) |
| 18:30 | Daily export and Databricks job (4.17) |
| 18:45 | Database backup to S3 (4.15) |
| 19:00 | Restore test of that backup (4.18) |
| 19:30 | PROD stops (every day) |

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

### For PROD on AWS (section 4)

| Tool | Version | Check |
| --- | --- | --- |
| AWS CLI v2, profile `fitops` | 2.x | `aws sts get-caller-identity --profile fitops` |
| Session Manager plugin | any recent | `session-manager-plugin --version` |
| Terraform | 1.10 or newer | `terraform version` |
| Docker Desktop, running (VM halted) | any recent | `docker version` |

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
| FitOps | http://192.168.56.10 (Traefik ingress, port 80; section 3) |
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

Measured on 7 Dec 2026: 23 min 26 s (`time vagrant up` on a fresh VM, see #660638), no manual step. After a rebuild, Jenkins asks for the first-login setup again (section 2.2).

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

## 3. FitOps on Kubernetes in DEV

FitOps runs in the namespace `fitops-dev` of the DEV VM, described as Kubernetes code and deployed by Flux from `main` on GitHub.

| Path | What it is |
| --- | --- |
| `deploy/base/` | FitOps described once: one folder per workload (`member-service`, `membership-service`, `class-service`, `notification-service`, `frontend`, `postgres`, `redis`), plus `configmap.yaml` and `ingress.yaml` |
| `deploy/overlays/dev/` | DEV differences: namespace `fitops-dev`, the same ECR images as PROD pinned by digest (pulled with the Secret `ecr-pull`, DR-25), 1 replica, database disk 2 Gi |
| `deploy/overlays/prod/` | PROD differences (used from Day 8): namespace `fitops-prod`, ECR images, 2 replicas, PodDisruptionBudgets |
| `clusters/dev/` | What Flux applies in DEV: the namespace (Pod Security `restricted`) and the dev overlay |
| `dev/load-images.sh` | Builds the images inside the VM and imports them into k3s. Offline fallback only: since DR-25, Jenkins builds, pushes to ECR and pins DEV (section 4.11) |

What runs in `fitops-dev`:

| Workload | Kind | Port | Memory request / limit | Storage |
| --- | --- | --- | --- | --- |
| member-service, membership-service, notification-service | Deployment | 8001, 8002, 8004 | 96 / 192 Mi | – |
| class-service | Deployment | 8003 | 96 / 192 Mi | – |
| frontend | Deployment | 8080 | 16 / 64 Mi | – |
| postgres | StatefulSet | 5432 | 128 / 384 Mi | PVC `data-postgres-0` (2 Gi in DEV) |
| redis | StatefulSet | 6379 | 32 / 96 Mi | PVC `data-redis-0` (1 Gi), append-only file |

Credentials come from the Secret `fitops-secrets`, created from the git-ignored `dev/secrets.env` (section 2.1). PostgreSQL creates `members_db`, `billing_db` and `classes_db`, each with its own user, on its first start with an empty disk.

All commands in this section run **inside the VM** (`cd dev && vagrant ssh`); the repository is at `/vagrant`.

### 3.1 Build the images

Normal way: merge a PR to `main`; Jenkins builds the changed images, pushes them to ECR and pins DEV (section 4.11). The commands below are the offline fallback only (DR-16, replaced by DR-25).

```bash
sudo bash /vagrant/dev/load-images.sh                  # all five, 20–30 minutes the first time
sudo bash /vagrant/dev/load-images.sh class-service    # only one, after a code change
sudo k3s ctr images ls -q | grep fitops                # the images k3s has
```

The script also restarts the deployments that already exist, so they use the new image.

### 3.2 Check the manifests before a pull request

```bash
cd /vagrant
kubectl kustomize deploy/overlays/dev > /dev/null && echo "dev builds"
kubectl kustomize deploy/overlays/prod > /dev/null && echo "prod builds"
kubectl kustomize clusters/dev > /dev/null && echo "clusters/dev builds"
kubectl apply -k deploy/overlays/dev --dry-run=server
```

Every line of the dry-run should end in `(server dry run)`.

### 3.3 Deploy

Normal way (GitOps): merge the change to `main`, then Flux applies it within about a minute. To apply it now:

```bash
flux reconcile kustomization fitops-cluster --with-source -n flux-system
flux get kustomizations                     # fitops-cluster  True  Applied revision: main@sha1:…
```

Test way, before a pull request only: `kubectl apply -k /vagrant/deploy/overlays/dev`. After the merge, Flux takes over the same objects. Do not change the cluster by hand afterwards (`kubectl edit`); Flux puts it back to what Git says.

### 3.4 Check it works

```bash
kubectl -n fitops-dev get pods,svc,pvc,ingress -o wide
```

Expected: 7 pods `1/1 Running` (five services, `postgres-0`, `redis-0`), both PVCs `Bound`, the ingress on `192.168.56.10`.

In the browser at http://192.168.56.10: register, buy a plan, book a class, see the notifications.

Pod Security `restricted` is on: an unsafe pod is refused.

```bash
kubectl -n fitops-dev run root-test --image=busybox --restart=Never -- sleep 5
# Error from server (Forbidden): … violates PodSecurity "restricted:latest" …
```

### 3.5 Data survives a restart

```bash
q() { kubectl -n fitops-dev exec postgres-0 -- psql -U postgres -d "$1" -tAc "$2"; }
q members_db "select count(*) from members"; q billing_db "select count(*) from payments"; q classes_db "select count(*) from bookings"
kubectl -n fitops-dev exec redis-0 -- redis-cli XLEN fitops-events
kubectl -n fitops-dev delete pod postgres-0 redis-0
kubectl -n fitops-dev wait --for=condition=Ready pod/postgres-0 pod/redis-0 --timeout=180s
q members_db "select count(*) from members"; q billing_db "select count(*) from payments"; q classes_db "select count(*) from bookings"
kubectl -n fitops-dev exec redis-0 -- redis-cli XLEN fitops-events
```

The numbers before and after are the same: each database pod keeps its own disk (PVC) when the pod is deleted.

### 3.6 Daily use

| Task | Command |
| --- | --- |
| See everything | `kubectl -n fitops-dev get all,pvc,ingress` |
| Logs of a service | `kubectl -n fitops-dev logs deploy/class-service -f` |
| Why a pod does not start | `kubectl -n fitops-dev describe pod <pod>` (Events at the bottom) |
| Restart a service | `kubectl -n fitops-dev rollout restart deploy/<service>` |
| New code in one service | merge a PR to `main`; Jenkins builds it and deploys it to DEV (section 4.11) |
| Change replicas, limits, settings | edit `deploy/…` on Windows → pull request → merge (Flux applies it) |
| Open a database shell | `kubectl -n fitops-dev exec -it postgres-0 -- psql -U postgres -d members_db` |
| Read the final YAML Flux applies | `kubectl kustomize /vagrant/clusters/dev \| less` |

### 3.7 Reset the DEV data

Deletes every member, payment, booking and event in DEV. Use it when the databases were created with other passwords.

```bash
kubectl -n fitops-dev delete statefulset postgres redis
kubectl -n fitops-dev delete pvc data-postgres-0 data-redis-0
flux reconcile kustomization fitops-cluster --with-source -n flux-system
```

Flux creates both again; PostgreSQL runs its init script on the new empty disk.

### 3.8 If something goes wrong

Look first: `kubectl -n fitops-dev get pods`, then `describe pod` and `logs` for the failing one.

| Symptom | Cause | Fix |
| --- | --- | --- |
| `ImagePullBackOff` | `ecr-pull` Secret missing or expired (ECR login lasts 12 h) | `sudo systemctl start fitops-dev-ecr-secret.service`, then delete the pod |
| `CreateContainerConfigError`, secret or key not found | DEV Secret missing | `sudo bash /vagrant/dev/setup-dev.sh --step secrets` |
| `forbidden: violates PodSecurity "restricted"` | A container breaks a security rule (root, privileges, capabilities) | The message names the field; fix it in `deploy/` |
| `0/1 Running` for a while | Readiness probe waiting for PostgreSQL or Redis | Wait; if it stays, check that service's logs |
| Logs say `password authentication failed` | The database was created earlier with other passwords | Reset the DEV data (section 3.7) |
| `CrashLoopBackOff` with `Read-only file system` | The program writes outside `/tmp` | Add an `emptyDir` volume for that folder in its `deployment.yaml` |
| `OOMKilled` | Memory above the limit | `describe pod`; raise the limit in `deploy/` or fix the cause |
| `404 page not found` at http://192.168.56.10 | Ingress or frontend not ready | `kubectl -n fitops-dev get ingress,pods` |
| `502 Bad Gateway` | The service behind `/api/...` is down | Logs of that service |
| Flux `kustomize build failed` | A YAML error on `main` | `kubectl kustomize /vagrant/clusters/dev` shows the line; fix it with a pull request |
| Pods `Pending`, `Insufficient memory` | VM memory full | `kubectl describe node fitops-dev`; stop Jenkins for now: `sudo systemctl stop jenkins` |

## 4. PROD on AWS

PROD is one t3a.medium EC2 in ap-south-1. Terraform creates it; at first boot cloud-init installs k3s and Flux with the same script as DEV (`scripts/install-k3s-flux.sh`, `ENVIRONMENT=prod`), and Flux deploys `clusters/prod` from GitHub. Nobody logs in to install anything.

```
laptop: set-secrets.sh → Parameter Store     push-images.sh → ECR     git merge → GitHub main
        terraform apply → EC2 → cloud-init → k3s + Flux → External Secrets → FitOps (port 80)
```

Two Terraform stacks: `infra/terraform/bootstrap` (state bucket, data buckets, ECR, SNS; kept for the whole project) and `infra/terraform/prod` (network, IAM, EC2, schedules; can be destroyed and rebuilt). Every command below is run from the repository root in Git Bash with:

```bash
export AWS_PROFILE=fitops
```

### 4.1 One-time setup (local files, never committed)

1. **Secrets** (new random values, different from DEV):
   ```bash
   mkdir -p ~/.fitops && chmod 700 ~/.fitops
   for k in JWT_SECRET POSTGRES_PASSWORD MEMBERS_DB_PASSWORD BILLING_DB_PASSWORD CLASSES_DB_PASSWORD; do
     echo "$k=$(openssl rand -hex 24)"; done > ~/.fitops/prod-secrets.env
   ```
2. **Flux deploy key for PROD** (read-only):
   ```bash
   ssh-keygen -t ed25519 -N "" -C flux-prod -f ~/.fitops/flux-prod-deploy-key
   ```
   GitHub → repository Settings → Deploy keys → Add: title `flux-prod`, paste the `.pub` line, **Allow write access unticked**.
3. Keep `~/.fitops/` safe: it is the only copy of the PROD secrets outside AWS.

### 4.2 Build the bootstrap stack (once per account)

```bash
cd infra/terraform/bootstrap
terraform init && terraform plan -out=tfplan && terraform apply tfplan && rm tfplan
```
Confirm the SNS subscription from the email AWS sends. (First build only: the stack starts with local state, then `backend.tf` is enabled and `terraform init -migrate-state` moves the state into the new bucket.)

### 4.3 Put the secrets into Parameter Store

```bash
bash scripts/set-secrets.sh
```
Expected: six `created` (or `updated`) lines and a table of names, all `SecureString`. Values are never printed.

### 4.4 Push the images and pin them

```bash
bash scripts/push-images.sh                 # all six images, or name some: push-images.sh generator
git diff deploy/overlays/prod/kustomization.yaml   # each image now has "digest: sha256:..."
```
Commit the overlay change, open a PR and merge it **before** building PROD: the new server reads `main` when it boots.

### 4.5 Build PROD

```bash
cd infra/terraform/prod
terraform init
terraform plan -out=tfplan        # first build: everything to add; later: check what changes
terraform apply tfplan && rm tfplan
cd ../../..
bash scripts/wait-prod.sh          # about 10–15 min on a new server
```

### 4.6 Check it works

```bash
bash scripts/prod-url.sh           # open it: sign up, log in, buy a plan, book a class
bash scripts/prod-shell.sh         # then, inside:
sudo -i
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
flux get kustomizations                                  # fitops-cluster, platform, apps: True
kubectl -n fitops-prod get pods                          # 2 of each service, postgres-0, redis-0: 1/1
kubectl -n fitops-prod get externalsecret                # fitops-secrets: SecretSynced
exit; exit
```
First-boot log on the server: `sudo tail -40 /var/log/fitops-cloud-init.log` (ends with `FitOps PROD first boot finished`).

### 4.7 Daily schedule (start 07:45, stop 19:30)

EventBridge Scheduler starts the server Monday to Friday at 07:45 and stops it every day at 19:30 (Dhaka time), around office hours 08:00–19:00, group `trainee-30251-fitops-schedules` (DR-35). It saves about 48% of the monthly cost (Cost Report). After a start FitOps comes back by itself in 2–4 min; **the public IP changes**, so use `prod-url.sh`.

| I want to… | Do this (in `infra/terraform/prod`) |
| --- | --- |
| Skip the next morning start (holiday, e.g. Wed 16 Dec) | `terraform apply -var holiday=true` the evening before; `terraform apply` the evening after |
| Work later than 19:30 | `terraform apply -var schedules_enabled=false`; `terraform apply` when done |
| See what the schedules did | `bash scripts/schedule-history.sh` |
| Stop or start by hand | `aws ec2 stop-instances` / `start-instances --instance-ids $(terraform output -raw instance_id)` |

Record every weekend or holiday stop with a note on Redmine.

### 4.8 Data generator

The CronJob `data-generator` (in `deploy/overlays/prod/generator-cronjob.yaml`) runs every hour from 09:00 to 18:00, Monday to Friday. Each run signs up 2–6 members through the real API; most buy a plan and many book a class.

```bash
# inside the SSM session, as root
kubectl -n fitops-prod get cronjob data-generator
kubectl -n fitops-prod get jobs                                   # last 7 runs
kubectl -n fitops-prod logs job/<job-name>                         # "run finished" with counts
kubectl -n fitops-prod create job --from=cronjob/data-generator gen-manual-$(date +%H%M)   # run now
kubectl -n fitops-prod patch cronjob data-generator -p '{"spec":{"suspend":true}}'          # pause now (Flux may undo it; to keep it paused, set suspend: true in Git)
```

### 4.9 Rebuild PROD from scratch

```bash
cd infra/terraform/prod
terraform destroy -auto-approve
cd ../../..
{ date; ( cd infra/terraform/prod && terraform apply -auto-approve ); bash scripts/wait-prod.sh; date; } 2>&1 | tee ~/rebuild-apply.log
```
Secrets, images and state survive (they are outside this stack). The database comes back by itself from the newest backup (restore-if-empty, DR-32, 4.18); take a manual backup just before. Measured on 22 Dec 2026 with restore-if-empty: 6 min 5 s from destroy to PROD READY, 0 rows lost (Recovery Test Report R2; first measured on 10 Dec without data: about 3 min 40 s, #660653).

Monitoring is **not** installed by a rebuild: the chart is paused in Git (DR-28). Install it later, when the app has run calmly for at least 15 min and `free -m` shows more than 1.5 GB available, never together with the rebuild (on 22 Dec that overloaded the server). Follow 4.12 "Monitoring on a new server". Then run `netpol-check.sh` (4.19) and install the CloudWatch agent (4.16).

### 4.10 Tags and names

```bash
bash scripts/check-tags.sh         # every row OK, last line "N resources, 0 with problems"
```

### 4.11 Releases, approval, rollback and autoscaling

**A release (nothing by hand):**
1. Merge a PR to `main`.
2. Within 5 min, Jenkins builds the changed images: tests → build → Trivy → push to ECR.
3. Jenkins pins DEV to the pushed digests (commit "Promote <sha> to DEV" by FitOps CI) and checks every DEV pod and the `/api/version/...` answers.
4. Jenkins waits for approval: open the build, click **Promote to PROD** (user `admin`, 30 min limit).
5. Jenkins pins PROD to the same digests ("Promote <sha> to PROD … approved by admin"). Flux on PROD applies it in about 1–2 min, and Jenkins waits until PROD answers with the new version.

**Check what runs where:**
```bash
curl -s http://192.168.56.10/api/version/class; echo          # DEV
curl -s "$(bash scripts/prod-url.sh)/api/version/class"; echo  # PROD
git log --oneline --author="FitOps CI" -6                      # the last promotions
```

**Roll PROD back (zero downtime):**
1. Start `bash scripts/request-loop.sh 300` in a second terminal.
2. On a branch, run `git revert --no-edit <the "Promote … to PROD" commit>`, then push, open the PR and merge.
3. Flux applies the previous digests within about 2 min. The loop shows the old version again, with `failed=0`.
4. No rebuild: the old images are still in ECR.

**Autoscaling:** class-service runs 2–4 pods on CPU (target 70% of 50m). Through SSM:
```bash
kubectl -n fitops-prod get hpa class-service
kubectl -n fitops-prod top pods
```

### 4.12 Monitoring (Prometheus, Alertmanager, Grafana)

PROD only, namespace `monitoring`, installed by Flux: Kustomization `monitoring` (`./monitoring/prod/stack`, the kube-prometheus-stack chart) and then `monitoring-config` (`./monitoring/prod/config`, what to scrape and the dashboards). See DR-26.

**How it runs now (DR-34, since 23 Dec):** Prometheus, Alertmanager, the operator, kube-state-metrics and node-exporter run all the time (about 410 MB). **Grafana is at 0** and is started only while someone looks at dashboards, because it needs about 350 MB and pushed the server into swap. The HelmRelease stays suspended (DR-28); its message "Running 'upgrade' action" is old and does nothing.

**Grafana on and off** (SSM shell, as root):
```bash
free -m | awk '/Mem/{print "available MB:", $7}'                  # over 850 MB before starting Grafana
kubectl -n monitoring scale deploy kube-prometheus-stack-grafana --replicas=1
kubectl -n monitoring rollout status deploy kube-prometheus-stack-grafana --timeout=180s
# ... use it (prod-ui.sh grafana on the laptop) ...
kubectl -n monitoring scale deploy kube-prometheus-stack-grafana --replicas=0     # always afterwards
```

**Monitoring at 0, bring it back** (after incident I1 or a stop rule), one part at a time, watching memory:
```bash
kubectl -n fitops-prod get pods        # all app pods 1/1 first; no release or rebuild running
free -m                                # more than 1.2 GB available
kubectl -n monitoring scale deploy kube-prometheus-stack-kube-state-metrics --replicas=1
kubectl -n monitoring scale deploy kube-prometheus-stack-operator --replicas=1   # starts Prometheus and Alertmanager
for i in $(seq 1 12); do echo "$(date +%T) available=$(free -m | awk '/Mem/{print $7}')MB load=$(cut -d' ' -f1 /proc/loadavg)"; kubectl -n monitoring get pods --no-headers | awk '{print "   ", $1, $2, $3}'; sleep 15; done
```
Expected (measured 23 Dec): Prometheus and Alertmanager `2/2` in about 35 s; available settles near 1,000 MB; load back under 1 within 3 min. **Stop rule:** under 600 MB available or a load above 4 that does not fall: Ctrl+C, then
```bash
kubectl -n monitoring scale deploy kube-prometheus-stack-operator --replicas=0
kubectl -n monitoring scale sts prometheus-kube-prometheus-stack-prometheus alertmanager-kube-prometheus-stack-alertmanager --replicas=0
```

**Monitoring on a new server** (after 4.9; the parts do not exist yet, so Helm must install them once): at a calm time (no job in the next 30 min, app calm for 15 min, more than 1.5 GB available), PR `suspend: false` in `monitoring/prod/stack/kube-prometheus-stack.yaml`, watch with the loop above, scale Grafana to 0 as soon as it exists, then PR `suspend: true`. If the stop rule hits: `flux suspend helmrelease kube-prometheus-stack -n monitoring`, scale everything in `monitoring` to 0, and PR `suspend: true` (Recovery Plan failure 10).

| Part | What it does | Reach it |
| --- | --- | --- |
| Prometheus | Scrapes every 30 s; keeps 3 days or 3 GB | `bash scripts/prod-ui.sh prometheus` → http://localhost:9090 |
| Alertmanager | E-mails FitOps alerts through SNS (section 4.13) | `bash scripts/prod-ui.sh alertmanager` → http://localhost:9093 |
| Grafana | Dashboards; folder **FitOps** = Services, SLO, Cluster, PostgreSQL, Redis. At 0 unless needed (above) | scale to 1, then `bash scripts/prod-ui.sh grafana` → http://localhost:3000, user `admin` |

`prod-ui.sh` opens an SSM port-forwarding tunnel (document `AWS-StartPortForwardingSession`) to the UI's NodePort on the server's 127.0.0.1. The security group stays port 80 only. Keep the window open while you use the page; Ctrl+C closes it. (`...ToRemoteHost` is not allowed for my IAM user.)

**Grafana password:** `GRAFANA_ADMIN_PASSWORD` in `~/.fitops/prod-secrets.env`, stored by `set-secrets.sh` as `/trainee-30251/fitops/grafana-admin-password`. Copy it without showing it:
```bash
grep '^GRAFANA_ADMIN_PASSWORD=' ~/.fitops/prod-secrets.env | cut -d= -f2- | tr -d '\r\n' | clip
```
To change it: edit the line, run `bash scripts/set-secrets.sh`, then in the SSM shell:
```bash
kubectl -n monitoring annotate externalsecret grafana-admin force-sync=$(date +%s) --overwrite
kubectl -n monitoring rollout restart deploy/kube-prometheus-stack-grafana
```

**Quick health check (SSM shell, as root):**
```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml               # needed by flux (kubectl works without it)
flux get kustomizations                                   # monitoring, monitoring-config: True
kubectl -n monitoring get helmrelease,pods,pvc
kubectl get --raw '/api/v1/namespaces/monitoring/services/kube-prometheus-stack-prometheus:http-web/proxy/api/v1/targets?state=active' \
  | grep -o '"health":"[a-z]*"' | sort | uniq -c        # every line "up"
free -m                                                   # "available" should stay above 400 MB
```

**What is scraped:** the 4 API services (`/metrics` on port `http`, ServiceMonitor `fitops-services`), PostgreSQL and Redis through `postgres-exporter` and `redis-exporter` in `fitops-prod` (`fitops-data`), Traefik (PodMonitor `traefik`), and the cluster itself (kubelet, API server, CoreDNS, kube-state-metrics, node-exporter).

**Change a dashboard:** edit `monitoring/prod/config/dashboards/<name>.json` in a PR. After the merge, Flux updates the ConfigMap and Grafana's sidecar reloads it within about 1 min. Edits made in the Grafana UI are not saved.

**Apply a monitoring change now** (otherwise Flux does it within 10 min). `monitoring-config` is its own Kustomization, so reconcile it too:
```bash
flux reconcile kustomization fitops-cluster --with-source -n flux-system
flux reconcile kustomization monitoring-config -n flux-system   # rules, AlertmanagerConfig, monitors, exporters, dashboards
```
Chart values (`monitoring/prod/stack/kube-prometheus-stack.yaml`) are **not** applied: the HelmRelease is paused (`suspend: true`, DR-28).

**Monitor a new service:** give its Service the label `app: <name>` and a port named `http` that serves `/metrics`, then add `<name>` to the list in `monitoring/prod/config/service-monitors.yaml`.

| Symptom | Check | Fix |
| --- | --- | --- |
| `monitoring` not Ready | `kubectl -n monitoring describe helmrelease kube-prometheus-stack` | Read the last event; image pulls or a timeout usually pass on the next try (3 retries) |
| `monitoring-config`: `no matches for kind ServiceMonitor` | `monitoring` not Ready yet | Wait for it; `flux reconcile kustomization monitoring-config -n flux-system` |
| Grafana page does not open, no Grafana pod | Grafana is at 0 on purpose (DR-34) | Scale it to 1 (above), wait for `rolled out` |
| Grafana pod `CreateContainerConfigError` | `kubectl -n monitoring get externalsecret grafana-admin` | Parameter missing: `bash scripts/set-secrets.sh` |
| A target is `down` | Prometheus → Status → Target health shows the error | Pod not Ready, wrong port name, or no `/metrics` |
| Tunnel opens, but the page is empty or reset | In the SSM shell: `curl -sI http://127.0.0.1:30300/login` | Grafana pod not Running, or the NodePort doesn't answer on 127.0.0.1 |
| Prometheus `OOMKilled` | `kubectl -n monitoring describe pod prometheus-kube-prometheus-stack-prometheus-0` | Check `free -m`; raise its limit a little or drop noisy metrics |
| Disk filling | `df -h /` | Retention is 3 days / 3 GB; lower `retentionSize` |

### 4.13 SLO and alerts (e-mail through SNS)

**SLO (DR-27):** 99 % of API requests without a 5xx; p95 under 500 ms (sign-up and login left out). Shown on **FitOps / SLO**.

**How an alert reaches you:**
1. A rule in `monitoring/prod/config/alert-rules.yaml` fires. Every FitOps alert has the label `namespace="fitops-prod"`.
2. The AlertmanagerConfig `fitops-email` (in `fitops-prod`, file `alertmanager-config.yaml`) routes it to SNS topic `trainee-30251-fitops-sns-alerts`.
3. The topic sends an e-mail from "AWS Notifications", subject `[FIRING] FitOps PROD: <alert> (<service>)`. When the alert clears, the same comes again with `[RESOLVED]`.

It takes about 2–3 min from failure to e-mail. No key is involved: Alertmanager uses the server's IAM role. Alerts without `namespace="fitops-prod"` (for example `Watchdog` or node alerts from the chart) are shown in Alertmanager but not e-mailed.

| Alert | Severity | Fires when | First thing to do |
| --- | --- | --- | --- |
| FitOpsServiceUnavailable | critical | a Deployment has 0 available pods for 1 min | `kubectl -n fitops-prod get pods`; `describe pod`; logs |
| FitOpsPostgresDown / FitOpsRedisDown | critical | the database does not answer for 1 min | `kubectl -n fitops-prod get pods postgres-0 redis-0`; logs |
| FitOpsErrorBudgetFastBurn | critical | over 14.4 % of a service's requests fail (1 h and 5 min) | FitOps / Services: which route; logs of that service; recent release? then roll back (4.11) |
| FitOpsNodeMemoryCritical | critical | under 150 MiB available | `free -m`; `kubectl top pods -A --sort-by=memory`; scale Grafana to 0 (below) |
| FitOpsErrorBudgetSlowBurn | warning | over 6 % fail (6 h and 30 min) | as fast burn, less urgent |
| FitOpsLatencyHigh | warning | p95 above 500 ms for 10 min | FitOps / Services latency and CPU panels; HPA |
| FitOpsNodeMemoryLow | warning | under 250 MiB available for 5 min | as above |
| FitOpsRedisMemoryHigh | warning | Redis above 90 % of 64 MB | FitOps / Redis |
| FitOpsNotificationConsumerDown | warning | notification-service stopped reading events | logs of notification-service |
| FitOpsEventsNotPublished | warning | a service could not write an event to Redis | Redis health; logs of that service |
| FitOpsMetricsDown | warning | a pod runs but does not answer `/metrics` for 3 min | logs; restart the pod |

**See what is firing:** `bash scripts/prod-ui.sh alertmanager` → http://localhost:9093 (or Prometheus → Alerts).

**Silence an alert during planned work:** Alertmanager UI → **New silence**: matcher `alertname="…"`, duration, and a comment with the Redmine number. Don't change rules for this.

**Test e-mail delivery:**
```bash
# 1. SNS only, with the server role (SSM shell)
aws sns publish --region ap-south-1 \
  --topic-arn arn:aws:sns:ap-south-1:072262450408:trainee-30251-fitops-sns-alerts \
  --subject "FitOps PROD: SNS test" --message "Test from the PROD server role."
# 2. The whole path Alertmanager -> SNS -> e-mail (a fake alert; it resolves by itself after ~5 min)
kubectl -n monitoring exec alertmanager-kube-prometheus-stack-alertmanager-0 -c alertmanager -- \
  amtool alert add FitOpsTestAlert severity=warning service=test namespace=fitops-prod \
  --annotation=summary="Test alert from Alertmanager" --alertmanager.url=http://localhost:9093
```

**Alert drill (#660675): stop a service, get both e-mails.** notification-service is used because stopping it only delays confirmations: events wait in Redis and are read when it comes back.
```bash
# SSM shell, as root
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
flux suspend kustomization apps -n flux-system           # otherwise Flux puts the pods back
kubectl -n fitops-prod scale deploy/notification-service --replicas=0
# ~2–3 min: [FIRING] FitOps PROD: FitOpsServiceUnavailable (notification-service)
flux resume kustomization apps -n flux-system            # restore = Flux applies Git again (2 replicas)
kubectl -n fitops-prod rollout status deploy/notification-service
# ~3–5 min: [RESOLVED] ...
```
Never leave `apps` suspended: check with `flux get kustomizations` that `apps` says `SUSPENDED False`. While `apps` is suspended, a release does not reach PROD.

**Memory and the paused chart (DR-28):**
- The monitoring HelmRelease has `suspend: true` in Git: Flux makes no Helm change on PROD, because one Helm upgrade overloaded the 4 GB server on 17 Dec.
- Before a release, a load test or the drill: `free -m`. If `available` is under ~600 MB, scale Grafana to 0 for the duration and back to 1 afterwards:
  ```bash
  kubectl -n monitoring scale deploy kube-prometheus-stack-grafana --replicas=0   # later: --replicas=1
  ```
- Grafana is normally at 0 (DR-34); it is the first thing to stop if the server gets slow, then look (`uptime`, `free -m`).
- **Full rebuild of PROD:** monitoring is installed later, on its own, as in 4.12 "Monitoring on a new server". Never together with the rebuild.
- Last tested on 23 Dec 2026 after DR-34: test alert e-mailed (`[FIRING]` 14:40, `[RESOLVED]` 14:46).

### 4.14 If something goes wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `start-session`: `TargetNotConnected` | agent not registered yet | wait 2–3 min after a start |
| `SessionManagerPlugin is not found` | plugin missing | install it, open a new Git Bash |
| AWS says `AccessDenied` on `parameter/C:/Program Files/Git/...` | Git Bash rewrote the path | `export MSYS_NO_PATHCONV=1` (the scripts already do) |
| Pods `ImagePullBackOff` | `ecr-pull` Secret missing or old | `sudo systemctl start fitops-ecr-secret.service`, then delete the pod |
| Pods `CreateContainerConfigError` | `fitops-secrets` not made yet | `kubectl -n fitops-prod get externalsecret`; check the parameter names |
| `flux get kustomizations`: `apps` not Ready | waiting for `platform`, or a pod not Ready | `flux get helmreleases -A`; `kubectl -n fitops-prod get pods` |
| Very slow first boot, `top` shows high `st` | CPU credits used up | the instance must be `unlimited` (DR-20): `aws ec2 describe-instance-credit-specifications` |
| Services: `no pg_hba.conf entry` / `database "postgres" does not exist` | PostgreSQL first setup was interrupted | reset the empty volume: suspend `apps`, scale postgres to 0, delete PVC `data-postgres-0`, resume |
| Server did not start in the morning | holiday switch on, or the start failed | `bash scripts/schedule-history.sh`; start by hand |
| Generator job failed | FitOps not up yet at that hour | `kubectl -n fitops-prod logs job/<name>`; the next hour runs again |
| A new job or connection fails with `Connection refused` or a timeout | No network policy allows that path (DR-33) | Add the path in `deploy/base/network-policies.yaml` or `deploy/overlays/prod/network-policies-prod.yaml` in a PR; check with `netpol-check.sh` (4.19) |
| A job fails in its first second with `Connection refused`, later runs work | New pods are let through the policies a moment after they start | Make the job wait for its target first (as the backup does with `pg_isready`, DR-33) |
| frontend shows several restarts after each morning start; previous log `host not found in upstream "member-service"` | nginx resolves the service names once at start; at boot the services are not registered yet, so nginx exits and Kubernetes restarts it until they are | Nothing: it is Ready within a few minutes (seen every start, e.g. 24 Dec 07:46). A later fix: resolve upstreams at request time (`resolver` + variables in the nginx template) |
| Server slow, swap in use, load above 4 | Memory full (often Grafana, or monitoring starting) | Scale Grafana to 0; if still slow, stop monitoring as in 4.12 (stop rule); Recovery Plan failure 10 |


### 4.15 Backups and restore

| What | Where | When | Kept |
| --- | --- | --- | --- |
| `pg_dump -Fc` of `members_db`, `billing_db`, `classes_db` + `globals.sql` (users, no passwords) + `SHA256SUMS` | `s3://trainee-30251-fitops-s3-backup/postgres/<YYYY-MM-DD>/` | CronJob `postgres-backup`, 18:45 Dhaka, Mon–Fri | 14 days (bucket lifecycle) |
| Snapshot of the root disk | not taken: the academy policy denies `ec2:CreateSnapshot`; the snapshot Lambda is in code with its schedule off (DR-30 update) | – | – |

Check (laptop, Git Bash, `AWS_PROFILE=fitops`):

```bash
aws s3 ls s3://trainee-30251-fitops-s3-backup/postgres/ --recursive | tail -8
```

Run a backup now (SSM shell on PROD, `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`):

```bash
kubectl -n fitops-prod create job --from=cronjob/postgres-backup postgres-backup-manual-$(date +%H%M)
kubectl -n fitops-prod logs -f job/postgres-backup-manual-<HHMM> -c upload
```

Restore one live database by hand (outline; the backups themselves are proven every evening by `restore-test`, 4.18):
1. Stop the service that uses it: `kubectl -n fitops-prod scale deploy <service> --replicas=0`.
2. Copy the dump into the postgres pod (download with role-backup in a one-off AWS CLI pod, then `kubectl cp`).
3. `pg_restore --clean --if-exists -d <db> /tmp/<db>.dump` inside the postgres pod as user `postgres`.
4. Scale the service back to 2 and check `/api/...` and the dashboards.

Whole disk lost: rebuild with Terraform (4.9); restore-if-empty brings the newest dumps back (4.18). There are no disk snapshots (above).

If the backup job fails: `kubectl -n fitops-prod get jobs -l app=postgres-backup`, then the logs of `dump` (database, password) or `upload` (role, bucket). An `AccessDenied` in `upload` means role-backup or the node role's `sts:AssumeRole` is missing (`infra/terraform/prod/backup.tf`).

### 4.16 CloudWatch and the outside probe

| What | Name |
| --- | --- |
| Agent (on the host, not in Kubernetes) | installed once with `scripts/install-cw-agent.sh` in the SSM shell (trainees may not create SSM associations; user-data must not change, DR-22); starts by itself on every boot; settings in parameter `/trainee-30251/fitops/cloudwatch-agent-config` |
| Log groups (7 days) | `/trainee-30251/fitops/syslog`, `/cloud-init`, `/containers`; `/aws/lambda/trainee-30251-fitops-lambda-probe` |
| Metrics | `FitOps/Host`: `mem_used_percent`, `swap_used_percent`, `disk_used_percent`; `FitOps/Probe`: `Up` (site, api, all), `LatencyMs` |
| Alarms → SNS e-mail | `-alarm-disk` (> 80 %), `-alarm-memory` (> 90 % for 15 min), `-alarm-status-system` (auto recover), `-alarm-status-instance` (auto reboot), `-alarm-probe` (down 10 min) |
| Probe | Lambda `trainee-30251-fitops-lambda-probe`, every 5 min Mon–Fri 08:00–19:25 Dhaka; off when `holiday = true` or `probe_enabled = false` |

Agent status (SSM shell): `systemctl status amazon-cloudwatch-agent --no-pager`. Change the agent config: edit `local.cw_agent_config` in `observability.tf`, apply, then run `scripts/install-cw-agent.sh` again in the SSM shell (it only reloads the settings). After a new server is built: run the script once.

Probe alarm e-mail: open the site from your phone; check `aws lambda invoke --function-name trainee-30251-fitops-lambda-probe out.json && cat out.json`, then the log group. A stopped server in service hours means the morning start failed: start it as in the start/stop section.

Working late after 19:25: the probe skips by itself; no alarm. Holiday: set `holiday = true` as before; it also pauses the probe.
### 4.17 Daily export and business report (#660684 to #660687, DR-31)

Every working day at 18:30 the CronJob `daily-export` sends the day's changed rows to `s3://trainee-30251-fitops-s3-data-raw/<table>/date=YYYY-MM-DD/` and the Databricks volume `/Volumes/workspace/fitops_raw/landing`, then starts the job `fitops-daily` (bronze -> checks -> silver -> gold). A failed run e-mails me. The report is the dashboard "FitOps daily report" on `workspace.fitops_gold` (DR-31).

| I want to... | Do this |
| --- | --- |
| Export now | `kubectl -n fitops-prod create job --from=cronjob/daily-export daily-export-manual-<n>` |
| See the last exports | `kubectl -n fitops-prod get jobs \| grep export`; `kubectl -n fitops-prod logs job/<name>` |
| Re-run or backfill a day | from `databricks/`: `databricks bundle run fitops_daily --params run_date=YYYY-MM-DD --profile fitops` |
| Rebuild silver and gold from raw | `databricks bundle run fitops_rebuild --params run_date=<latest>,reload_bronze=yes --profile fitops` |
| Change the job or the dashboard | edit `databricks/`, PR, merge, then `databricks bundle deploy --profile fitops` from `main` |
| A day failed its checks | read `workspace.fitops_bronze.check_results` for that day, fix the cause, export again the same day, re-run the job |
| Rotate the Databricks token | new token -> `DATABRICKS_TOKEN` in `~/.fitops/prod-secrets.env` -> `bash scripts/set-secrets.sh` (read at every run) |

### 4.18 Restore test and restore-if-empty (#660689, DR-32)

| What | When | Where it shows |
| --- | --- | --- |
| CronJob `restore-test`: newest backup into scratch databases `restore_test_<db>`, row counts compared with live, scratch dropped | 19:00 Dhaka, Mon–Fri (after the 18:45 backup) | `kubectl -n fitops-prod get jobs -l app=restore-test`; log of container `restore` |
| Restore-if-empty: init container `fetch-backup` + `restore-databases.sh` in PostgreSQL's first start | Only when postgres-0 starts on an empty volume (rebuild, new disk) | logs of postgres-0, lines starting `restore-if-empty:` |

Run the restore test now (SSM shell on PROD, `export KUBECONFIG=/etc/rancher/k3s/k3s.yaml`). Take a fresh backup first if you want every table to match exactly:

```bash
b=postgres-backup-manual-$(date +%H%M)
kubectl -n fitops-prod create job --from=cronjob/postgres-backup $b
kubectl -n fitops-prod wait --for=condition=complete --timeout=300s job/$b
r=restore-test-manual-$(date +%H%M)
kubectl -n fitops-prod create job --from=cronjob/restore-test $r
kubectl -n fitops-prod wait --for=condition=complete --timeout=300s job/$r
kubectl -n fitops-prod logs job/$r -c download
kubectl -n fitops-prod logs job/$r -c restore
```

Expected: one line per table with BACKUP and LIVE counts and `same`, the restore time of each database, and `problems=0`. `DIFFERENT` after a manual backup means rows changed in between (the generator runs at :00 from 09:00 to 18:00); run both again. `RESTORE FAILED` or a failed `download` means the backup itself is broken: check the `postgres-backup` job (4.15).

Row counts of the live databases (paste once per shell):

```bash
counts() { for q in "members_db:members" "billing_db:plans subscriptions payments" "classes_db:trainers sessions bookings"; do db=${q%%:*}; for t in ${q#*:}; do printf '%s.%s=%s\n' "$db" "$t" "$(kubectl -n fitops-prod exec postgres-0 -c postgres -- psql -U postgres -d "$db" -tAc "SELECT count(*) FROM $t")"; done; done; }
counts | tee /tmp/counts-$(date +%H%M).txt
```

Before a planned rebuild (4.9): take a manual backup (first three lines above) and save `counts`. After the rebuild, check that PostgreSQL restored itself:

```bash
kubectl -n fitops-prod logs postgres-0 -c fetch-backup
kubectl -n fitops-prod logs postgres-0 -c postgres | grep restore-if-empty
kubectl -n fitops-prod get job exporter-db-user            # Complete: exporter_user has its password again
counts | diff /tmp/counts-before.txt - && echo "same rows as before"
```

| Log line | Meaning | Action |
| --- | --- | --- |
| `the volume already has a database, nothing to fetch` | Normal restart, data kept | None |
| `backup <date> fetched and checked` then `finished ... errors=0` | Restored from that backup | Compare `counts` |
| `no backup in s3://.../postgres/, PostgreSQL starts empty` | Bucket has no complete backup | Expected only on a brand-new account |
| `fetch-backup` in `Init:Error` / `CrashLoopBackOff` | S3 or role-backup did not answer; PostgreSQL waits instead of starting empty | `kubectl logs postgres-0 -c fetch-backup`; check role-backup (4.15) |
| `ERROR <db> was NOT restored` | That database was restored all-or-nothing and failed; it is empty | Restore it by hand (4.15) from the same backup |

Restore one live database by hand: the outline in 4.15 still applies; the dump comes from the same `s3://trainee-30251-fitops-s3-backup/postgres/<date>/` folder that `restore-test` proves every evening.

### 4.19 Network policies (#660692, DR-33)

Inside `fitops-dev` and `fitops-prod` everything is denied by default; each component may only make the connections it needs. Kubelet health probes are not affected. Files: `deploy/base/network-policies.yaml` (10 policies, DEV and PROD) and `deploy/overlays/prod/network-policies-prod.yaml` (6 more, PROD only).

| From | May reach |
| --- | --- |
| Traefik (kube-system), data-generator | frontend :8080 |
| frontend | member :8001, membership :8002, class :8003, notification :8004 |
| member-service | postgres :5432 |
| membership-service | postgres :5432, redis :6379 |
| class-service | postgres, redis, membership-service :8002 |
| notification-service | redis :6379 |
| postgres-backup, restore-test, daily-export, postgres-exporter | postgres :5432 |
| redis-exporter | redis :6379 |
| Prometheus (namespace `monitoring`) | metrics ports 8001–8004, 9187, 9121 |
| every pod | DNS (CoreDNS) only |
| postgres (`fetch-backup`), postgres-backup, restore-test, daily-export | the instance metadata 169.254.169.254:80 and HTTPS (443) outside the private ranges: the only pods that use AWS |

**Check** (expected: `expected results: 14, unexpected: 0`; exit code 0):
```bash
# DEV, in the VM
cd /vagrant && bash scripts/netpol-check.sh fitops-dev
# PROD, SSM shell as root: the script must be on the server (kept across reboots and stop/start, lost on a rebuild);
# to copy it: cat > /root/netpol-check.sh, paste the file, Ctrl+D
bash /root/netpol-check.sh fitops-prod
```

**Add a new service, job or connection:** in the same PR, add an `ingress` rule on the target and an `egress` rule on the caller (labels `app: <name>`), add a line to `netpol-check.sh` if it is a main path, test on DEV with `kubectl -n fitops-dev apply -f deploy/base/network-policies.yaml` and the check, then merge. A blocked path shows as `Connection refused` or a timeout. A job that connects in its first second must wait for its target first (a new pod is let through a moment after it starts; the backup waits with `pg_isready`).

### 4.20 Daily operation

**Morning** (after 08:00, laptop and SSM shell):
```bash
bash scripts/prod-url.sh                                  # open it: the site loads, log in works
bash scripts/prod-shell.sh                                # then: sudo -i; export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
uptime; free -m                                           # load under 1 when calm; available near 1,000 MB
kubectl -n fitops-prod get pods | grep -v Completed       # every pod 1/1 Running
flux get kustomizations                                   # every line True
kubectl -n monitoring get pods                            # Prometheus and Alertmanager 2/2; no Grafana pod (normal)
kubectl -n fitops-prod get jobs --sort-by=.metadata.creationTimestamp | tail -6
                                                          # yesterday's export, backup and restore test: Complete
```

**Evening** (after 19:00, before the 19:30 stop):
```bash
kubectl -n fitops-prod get jobs --sort-by=.metadata.creationTimestamp | tail -4
kubectl -n fitops-prod logs job/$(kubectl -n fitops-prod get jobs -l app=restore-test --sort-by=.metadata.creationTimestamp -o name | tail -1 | cut -d/ -f2) -c restore | tail -1
                                                          # "... problems=0"
```
Also check the inbox: no `[FIRING]` mails from the day, or each one answered (4.13).

| Not OK | Go to |
| --- | --- |
| Site does not load, pods not Ready | 4.14, then 4.13 table |
| A job failed | 4.15 (backup), 4.18 (restore test), 4.17 (export), 4.8 (generator) |
| Memory low, swap in use | 4.12 (Grafana to 0, stop rule) |
| Server not started | 4.7 (`schedule-history.sh`, start by hand) |

**Every Friday:** `bash scripts/check-tags.sh` (4.10), the cost check (4.21), the newest backups in S3 (4.15), and a Redmine note for the weekend stop.

### 4.21 Security review and cost check

| Check | How | Expected |
| --- | --- | --- |
| Secret scan, config scan, IAM and security group | Commands in `docs/09-security-review.md` section 6 (DEV VM and laptop, read-only) | 0 secrets; config findings only those decided in the review; IAM unchanged |
| Cost | Commands in `docs/cost-log.md` and `docs/05-cost-report.md` section 7 (laptop) | A working day about $0.45–0.55, a stopped day about $0.09 |

After a change to IAM, the security group or a new image, repeat the matching check and add a line to the review or the cost log.

### 4.22 Demo day and handover

**Demo (Tue 29 Dec, 08:00).** The scheduled start (07:45) is too close, so start PROD by hand:
```bash
# laptop, about 07:00
export AWS_PROFILE=fitops MSYS_NO_PATHCONV=1
aws ec2 start-instances --region ap-south-1 --instance-ids $(cd infra/terraform/prod && terraform output -raw instance_id)
bash scripts/wait-prod.sh                                 # PROD READY
bash scripts/prod-url.sh
```
Then the morning check (4.20). At about 07:40, Grafana to 1 (4.12) and open the tunnels you need (`prod-ui.sh grafana`, `prod-ui.sh alertmanager`). The 07:45 schedule finds the server running and changes nothing. Have the screenshots ready in case the live demo fails. After the demo, Grafana back to 0.

**Handover, after the demo.** In this order; check every plan before applying, and touch only `trainee-30251` resources:
1. Final manual backup (4.15) and `counts` saved (4.18).
2. `cd infra/terraform/prod && terraform plan -destroy -no-color` (only the prod stack), then `terraform destroy`.
3. Bootstrap stack (backups, images, raw data, state bucket): destroy only when the instructor confirms; it deletes the backups and images for good.
4. Remove what Terraform did not create: the parameters under `/trainee-30251/fitops/` (`aws ssm delete-parameters`), the Flux deploy keys on GitHub (Settings → Deploy keys), the Databricks token, and the CI access key in Jenkins.
5. Two days later, check Cost Explorer: no new daily cost (4.21).
