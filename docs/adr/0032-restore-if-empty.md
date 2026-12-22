# DR-32 · Restore-if-empty inside PostgreSQL's first start

**Status:** Accepted · Tue 22 Dec 2026 · Supersedes DR-22 · Changes TSD 7 (restore-if-empty was planned as a separate Job)

**Problem.** A full PROD rebuild (`terraform destroy` + `apply`) gives a new, empty disk, so PostgreSQL comes back without data (DR-22). The dumps are in S3 every working evening (DR-30), but nothing loads them back by itself. The services create their tables and seed rows (plans, trainers) as soon as they can connect, so "the database is empty" must be decided before any service connects.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Restore inside PostgreSQL's first start** (chosen): init container `fetch-backup` downloads the newest complete backup and checks SHA256SUMS; `restore-databases.sh` in `/docker-entrypoint-initdb.d` loads it | Runs only when the volume is empty (PostgreSQL itself decides); PostgreSQL listens only on its local socket during the restore, so no service can write first; no new role, RBAC or host change | A failed table can only be logged, not stop the start (it is restored all-or-nothing and the restore test shows it); a large backup slows the first start (startup probe allows 5 min) |
| Separate Job after PostgreSQL is ready (the TSD plan) | Own logs; easy to re-run | Races with the services, which create tables and seed rows first, so "empty" is unclear; would have to stop the services (RBAC) or restore over live connections |
| Restore from the server's cloud-init | Before Kubernetes starts | Changing `user_data` replaces PROD (DR-22); needs AWS CLI and psql on the host; logic outside Git and Flux |

**Decision.** PROD overlay only: a patch adds `fetch-backup` (AWS CLI, profile `backup` from ConfigMap `backup-aws-config`, node role to role-backup) to the PostgreSQL StatefulSet, and `restore-databases.sh` is merged into ConfigMap `postgres-init` after `init-databases.sh`. If the volume already holds a database, `fetch-backup` does nothing. If S3 or the role fails, `fetch-backup` fails and Kubernetes retries, so PostgreSQL never starts empty while a backup may exist. A bucket with no backup starts empty. The backup has no passwords: the service users get theirs from `init-databases.sh`, and Job `exporter-db-user` sets exporter_user's. A daily CronJob `restore-test` (19:00) restores the newest backup into scratch databases and compares row counts with live, so the backup is proven every day, not assumed. DEV is unchanged.

**Why.** PostgreSQL already knows exactly when its volume is new. Hooking into that step needs no extra permissions and has no race with the services.

**Consequences.** A rebuild loses only what changed since the last backup (18:45 each working day). Take a manual backup before a planned rebuild (runbook 4.18). The init container runs at every start of postgres-0 but exits at once when data exists. The first merge restarts postgres-0 once (the pod template changes).
