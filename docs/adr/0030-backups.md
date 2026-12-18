# DR-30 · Backups: pg_dump to S3 plus a daily disk snapshot

**Status:** Accepted · Fri 18 Dec 2026

**Problem.** PostgreSQL holds all members, payments and bookings on one server. A bad change, a deleted table or a lost server must not lose more than one working day of data, and the data must come back without me copying files by hand.

**Options.**

| Option | Pros | Cons | Restore |
| --- | --- | --- | --- |
| **pg_dump to S3 + daily disk snapshot** (chosen) | Per-database files that restore into a new server; daily snapshot of the whole disk as a second copy; no extra service; cheap | Up to one day of data can be lost; the dump job uses about 100 MB for a minute | `pg_restore` per database, or a new volume from the snapshot |
| Only EBS snapshots | No job to run | Crash-consistent only; restoring means swapping the whole disk; no single database | Whole disk |
| WAL archiving (pgBackRest / WAL-G) | Point-in-time restore, minutes of loss | More moving parts and memory; too much for a 4 GB server and a two-week project | Point in time |
| Amazon RDS | Managed backups | Not in the allowed services; extra cost | Point in time |

**Decision.** A CronJob in `fitops-prod` runs at 18:45 Dhaka on working days: `pg_dump -Fc` of `members_db`, `billing_db` and `classes_db`, plus users and grants without passwords, uploaded to `s3://trainee-30251-fitops-s3-backup/postgres/<date>/` as `trainee-30251-fitops-role-backup`. The pod has no stored key: it uses the server's node role from the instance metadata and switches to role-backup, which may only write and read `postgres/*`. A small Lambda, started by EventBridge Scheduler at 19:00 Dhaka on working days, snapshots the root disk (found by its Name tag) and keeps the newest 3. Data Lifecycle Manager was the first choice, but trainees may not create DLM policies (`dlm:TagResource` denied), so the Lambda does the same job in about 40 lines. The bucket keeps dumps 14 days (versioned, encrypted, public access blocked).

**Why.** Dumps are small, portable between servers and PostgreSQL versions, and let me restore one database. The snapshot covers everything else on the disk (Prometheus data, k3s state). Both run without me and cost a few cents.

**Consequences.** Up to one working day of data can be lost (accepted for this project). Restore steps are in runbook 4.15 and are tested in Week 4. In Week 4 the rebuild (`terraform apply` from nothing) is extended to restore the latest dump. Passwords are not in the dumps: they come from Parameter Store when the users are recreated.

**Update (18 Dec).** The academy ISOLATION policy denies `ec2:CreateSnapshot` to trainees (statement `EC2NotMineEC2`: a new snapshot has no Owner tag yet, so it never counts as "mine"), and the permissions boundary gives roles no snapshot permission. The snapshot Lambda stays in code with its schedule off (`snapshot_enabled = false`). The daily pg_dump in S3 is the backup. I asked the instructor whether snapshots should be allowed.
