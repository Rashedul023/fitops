# DR-31 · Daily report: incremental export from PROD, medallion job in Databricks

**Status:** Accepted · Mon 21 Dec 2026

**Problem.** Every working day the gym's data must reach a business report (BR-08) without me: only what changed, nothing lost if a run fails, no duplicates if a day runs twice, no personal data in the report, and raw files kept so the report can be rebuilt.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Export CronJob in PROD with a watermark, JSON Lines + manifest to S3 raw and the Databricks volume, then a bundle job: bronze, checks, silver MERGE, gold** (chosen) | PROD pushes, Databricks never needs AWS access; only changed rows travel; raw copy in S3 forever; same day twice gives the same result; everything in Git | One more image and role; the watermark must be handled carefully |
| Full export of every table every day | Very simple; no watermark | Grows every day; hides what changed; more work for the Free Edition quota |
| Databricks reads S3 directly (external location) | No upload step | Needs an AWS role that Databricks may assume (a storage credential): more access into AWS than an upload, and more setup on Free Edition |
| Copy the pg_dump files | Backup already exists | Binary dumps cannot be read by Spark; personal data would leave PROD |

**Decision.**
- **Export** (`tools/exporter`, CronJob `daily-export`, 18:30 Mon-Fri Dhaka). Read-only user `exporter_user` (members: only `id`, `created_at`, `updated_at`, by column grant). Rows with `updated_at` after the watermark in `s3://…-data-raw/_state/watermark.json`, minus a 5-minute overlap. Files `<table>/date=YYYY-MM-DD/<table>.jsonl` and `_manifests/date=…/_manifest.json` (rows, SHA-256, payment totals) to S3 and the volume; watermark saved only after every upload; then `run-now` of `fitops-daily` with `run_date`. AWS access as `role-exporter` (role chaining from the node role); Databricks host and token from Parameter Store.
- **Job** (`databricks/`, Asset Bundle), on the Day 4 layout (one schema per layer: `fitops_raw` volume `landing`, `fitops_bronze`, `fitops_silver`, `fitops_gold`): bronze (text, replace the day) → data checks → silver (`MERGE` on `id`, update only if `updated_at` is newer) → gold (rebuilt from silver). Failure e-mail from the job.

**Changes from the Technical Specification.** Export at 18:30, not 16:30 (the generator now runs until 18:00). Data checks run before silver, not after, so a broken day reaches neither silver nor gold. `plans` is exported whole every day (no `updated_at`).

**Why.** Small daily files, exact re-runs, and a raw copy the client owns. Each part can be run and checked on its own.

**Consequences.** A failed export is caught by the job not running (no report that day); the next export starts from the old watermark, so nothing is lost. After a full PROD rebuild the database is empty (DR-22): the export then sends nothing new until data returns. Re-run, backfill and rebuild steps are in runbook 4.17.
