#!/usr/bin/env python3
"""FitOps daily export (#660684, BR-08): the day's changed rows leave PROD automatically.

Runs as a Kubernetes CronJob in PROD every working day at 18:30 (Asia/Dhaka), after the
generator's last run (18:00) and before the backup (18:45) and the server stop (19:30).

  1. Reads the watermark from S3 (_state/watermark.json): where the last export stopped.
  2. Reads every row changed since then (updated_at), with the read-only user exporter_user.
     Members leave as id + dates only: no name, e-mail, phone or password hash (the database
     grant itself only allows those three columns).
  3. Writes one JSON Lines file per table and a _manifest.json (row counts, payment totals,
     SHA-256 of each file) for the day:  <table>/date=YYYY-MM-DD/<table>.jsonl
  4. Uploads the same files to S3 raw (the client's permanent copy) and to the Databricks
     Unity Catalog volume (Files API).
  5. Saves the new watermark, only after every upload worked, so a failed run loses nothing.
  6. Starts the Databricks job "fitops-daily" with run_date = the day.

Credentials: none stored in the image. AWS: the node role from the instance metadata, then
role-exporter (AWS_PROFILE=exporter). Databricks host and token: Parameter Store, read through
role-exporter. Database password: the Secret fitops-secrets (EXPORTER_DB_PASSWORD).

Same day twice: the second run starts again from the same lower bound, so it rewrites the day
with a superset of the first run (S3 keeps the old version). Nothing is lost or duplicated.

Local test without AWS or Databricks:  DRY_RUN=1 OUT_DIR=./out python exporter.py
"""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from decimal import Decimal
from pathlib import Path
from zoneinfo import ZoneInfo

import psycopg

TZ = ZoneInfo("Asia/Dhaka")
OVERLAP = dt.timedelta(minutes=5)   # re-read a few minutes before the watermark: late commits are not missed
STATE_KEY = "_state/watermark.json"

# (database, table, columns, incremental?)  Plans has no updated_at: it is a tiny price list,
# exported whole every day (a snapshot).
TABLES = [
    ("members_db", "members", ["id", "created_at", "updated_at"], True),
    ("billing_db", "plans", ["id", "code", "name", "duration_days", "price", "currency"], False),
    ("billing_db", "subscriptions",
     ["id", "member_id", "plan_id", "start_date", "end_date", "created_at", "updated_at"], True),
    ("billing_db", "payments",
     ["id", "member_id", "subscription_id", "amount", "currency", "status", "method",
      "created_at", "updated_at"], True),
    ("classes_db", "sessions",
     ["id", "title", "trainer_id", "starts_at", "duration_min", "capacity", "location",
      "created_at", "updated_at"], True),
    ("classes_db", "bookings",
     ["id", "session_id", "member_id", "status", "checked_in_at", "created_at", "updated_at"], True),
]


def log(msg: str) -> None:
    print(f"{dt.datetime.now(TZ):%H:%M:%S} {msg}", flush=True)


# ------------------------------------------------------------------ small pure helpers (unit tested)

def run_date_from_env(value: str | None, now: dt.datetime | None = None) -> str:
    """RUN_DATE if given (YYYY-MM-DD), otherwise today's date in Dhaka."""
    if value:
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
            raise ValueError(f"RUN_DATE must look like 2026-12-21, got {value!r}")
        dt.date.fromisoformat(value)   # also rejects 2026-02-30
        return value
    return (now or dt.datetime.now(TZ)).astimezone(TZ).date().isoformat()


def lower_bound(state: dict | None, run_date: str) -> str | None:
    """Where this export starts. None = first export ever: everything (full load)."""
    if not state:
        return None
    if state.get("last_run_date") == run_date:   # same day again: redo the whole day
        return state.get("lower")
    return state.get("upper")


def to_json_value(value):
    """JSON-safe value: timestamps in UTC ISO 8601, dates ISO, money as text (no float rounding)."""
    if isinstance(value, dt.datetime):
        return value.astimezone(dt.timezone.utc).isoformat()
    if isinstance(value, dt.date):
        return value.isoformat()
    if isinstance(value, Decimal):
        return str(value)
    return value


def to_jsonl(columns: list[str], rows: list[tuple]) -> bytes:
    lines = [json.dumps({c: to_json_value(v) for c, v in zip(columns, row)}, separators=(",", ":"))
             for row in rows]
    return ("\n".join(lines) + ("\n" if lines else "")).encode()


def payment_totals(columns: list[str], rows: list[tuple]) -> dict:
    """Totals the data checks compare with (by status, money as text)."""
    status_i, amount_i = columns.index("status"), columns.index("amount")
    out: dict[str, dict] = {}
    for row in rows:
        s = out.setdefault(row[status_i], {"count": 0, "amount": Decimal("0")})
        s["count"] += 1
        s["amount"] += row[amount_i]
    return {k: {"count": v["count"], "amount": str(v["amount"])} for k, v in sorted(out.items())}


def file_key(table: str, run_date: str) -> str:
    return f"{table}/date={run_date}/{table}.jsonl"


def manifest_key(run_date: str) -> str:
    return f"_manifests/date={run_date}/_manifest.json"


# ------------------------------------------------------------------ where the files go

class LocalStore:
    """DRY_RUN: a folder instead of S3 and the volume."""

    def __init__(self, root: str):
        self.root = Path(root)

    def get_json(self, key: str):
        p = self.root / key
        return json.loads(p.read_text()) if p.exists() else None

    def put(self, key: str, body: bytes) -> None:
        p = self.root / key
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(body)


class S3Store:
    def __init__(self, bucket: str):
        import boto3                                   # only needed in PROD
        self.bucket = bucket
        self.s3 = boto3.client("s3")

    def get_json(self, key: str):
        try:
            body = self.s3.get_object(Bucket=self.bucket, Key=key)["Body"].read()
        except self.s3.exceptions.NoSuchKey:
            return None
        return json.loads(body)

    def put(self, key: str, body: bytes) -> None:
        self.s3.put_object(Bucket=self.bucket, Key=key, Body=body, ServerSideEncryption="AES256")


class Databricks:
    """Files API upload + Jobs API run-now, with the standard library only."""

    def __init__(self, host: str, token: str, volume_path: str):
        self.host = host.rstrip("/")
        if not self.host.startswith("https://"):
            self.host = "https://" + self.host
        self.token = token
        self.volume_path = volume_path.rstrip("/")     # /Volumes/<catalog>/<schema>/<volume>

    def _call(self, method: str, path: str, body: bytes | None = None, content_type="application/json"):
        req = urllib.request.Request(self.host + path, data=body, method=method)
        req.add_header("Authorization", f"Bearer {self.token}")
        if body is not None:
            req.add_header("Content-Type", content_type)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:            # show Databricks' message, never the token
            raise RuntimeError(f"Databricks {method} {path.split('?')[0]}: HTTP {e.code} "
                               f"{e.read().decode(errors='replace')[:300]}") from None

    def upload(self, key: str, body: bytes) -> None:
        # the folder first (like mkdir -p; nothing happens if it exists), then the file
        folder = urllib.parse.quote(f"{self.volume_path}/{key.rpartition("/")[0]}")
        self._call("PUT", f"/api/2.0/fs/directories{folder}")
        path = urllib.parse.quote(f"{self.volume_path}/{key}")
        self._call("PUT", f"/api/2.0/fs/files{path}?overwrite=true", body, "application/octet-stream")

    def run_job(self, job_name: str, run_date: str) -> int:
        jobs = self._call("GET", "/api/2.1/jobs/list?" + urllib.parse.urlencode({"name": job_name}))
        found = [j["job_id"] for j in jobs.get("jobs", [])]
        if len(found) != 1:
            raise RuntimeError(f"expected exactly one Databricks job named {job_name!r}, found {len(found)}")
        run = self._call("POST", "/api/2.1/jobs/run-now",
                         json.dumps({"job_id": found[0], "job_parameters": {"run_date": run_date}}).encode())
        return run["run_id"]


def read_parameter(name: str) -> str:
    import boto3
    return boto3.client("ssm").get_parameter(Name=name, WithDecryption=True)["Parameter"]["Value"].strip()


# ------------------------------------------------------------------ the export

def export_tables(lower: str | None) -> tuple[dict, dict, str]:
    """Reads the changed rows of every table. Returns (files, table info, upper bound)."""
    files: dict[str, tuple[list[str], list[tuple]]] = {}
    upper = None
    by_db: dict[str, list] = {}
    for db, table, cols, incremental in TABLES:
        by_db.setdefault(db, []).append((table, cols, incremental))

    for db, tables in by_db.items():
        # one consistent snapshot per database; the session can only read (role setting + this flag)
        with psycopg.connect(dbname=db, application_name="fitops-exporter") as conn:
            conn.read_only = True
            conn.isolation_level = psycopg.IsolationLevel.REPEATABLE_READ
            with conn.cursor() as cur:
                if upper is None:                      # one upper bound for the whole export
                    cur.execute("SELECT now()")
                    upper = cur.fetchone()[0].astimezone(dt.timezone.utc).isoformat()
                for table, cols, incremental in tables:
                    sql = f"SELECT {', '.join(cols)} FROM {table}"
                    args: dict = {}
                    if incremental:
                        sql += " WHERE updated_at <= %(upper)s"
                        args["upper"] = upper
                        if lower:
                            sql += " AND updated_at > %(lower)s::timestamptz - %(overlap)s"
                            args.update(lower=lower, overlap=OVERLAP)
                    sql += " ORDER BY id"
                    cur.execute(sql, args)
                    files[table] = (cols, cur.fetchall())
                    log(f"read {table:<14} {len(files[table][1]):>6} rows")
    return files, by_db, upper


def main() -> int:
    run_date = run_date_from_env(os.environ.get("RUN_DATE"))
    dry_run = os.environ.get("DRY_RUN") == "1"
    version = os.environ.get("APP_VERSION", "dev")
    log(f"FitOps export {version} for {run_date}{' (DRY_RUN: local folder only)' if dry_run else ''}")

    store = LocalStore(os.environ.get("OUT_DIR", "./out")) if dry_run else S3Store(os.environ["BUCKET"])
    state = store.get_json(STATE_KEY)
    lower = lower_bound(state, run_date)
    log(f"window: changed after {lower or 'the beginning (first export: everything)'}"
        f"{' minus 5 min overlap' if lower else ''}")

    files, _, upper = export_tables(lower)
    log(f"window: up to {upper}")

    manifest = {
        "run_date": run_date,
        "exported_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "exporter_version": version,
        "window": {"after": lower, "overlap_minutes": int(OVERLAP.total_seconds() // 60), "until": upper},
        "tables": {},
    }
    bodies: dict[str, bytes] = {}
    for table, (cols, rows) in files.items():
        body = to_jsonl(cols, rows)
        key = file_key(table, run_date)
        bodies[key] = body
        info = {"file": key, "rows": len(rows), "sha256": hashlib.sha256(body).hexdigest()}
        if table == "payments":
            info["by_status"] = payment_totals(cols, rows)
        manifest["tables"][table] = info
    total = sum(t["rows"] for name, t in manifest["tables"].items() if name != "plans")
    if total == 0:
        manifest["empty_reason"] = os.environ.get("EMPTY_REASON", "")   # e.g. "holiday": the checks accept it
    bodies[manifest_key(run_date)] = json.dumps(manifest, indent=2).encode()

    dbx = None
    if not dry_run:
        dbx = Databricks(read_parameter(os.environ["DATABRICKS_HOST_PARAM"]),
                         read_parameter(os.environ["DATABRICKS_TOKEN_PARAM"]),
                         os.environ["VOLUME_PATH"])

    for key, body in bodies.items():                   # data files first, the manifest last
        store.put(key, body)
        if dbx:
            dbx.upload(key, body)
        log(f"wrote {key} ({len(body)} bytes){' to S3 and the volume' if dbx else ''}")

    new_state = {"last_run_date": run_date, "lower": lower, "upper": upper,
                 "saved_at": dt.datetime.now(dt.timezone.utc).isoformat()}
    store.put(STATE_KEY, json.dumps(new_state, indent=2).encode())
    log(f"watermark saved: next export starts after {upper}")

    if dbx and os.environ.get("TRIGGER_JOB", "1") == "1":
        run_id = dbx.run_job(os.environ.get("JOB_NAME", "fitops-daily"), run_date)
        log(f"Databricks job {os.environ.get('JOB_NAME', 'fitops-daily')} started: run_id {run_id} (run_date {run_date})")

    log(f"done: {total} changed rows exported for {run_date}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:                           # one clear line in the job log, then fail
        log(f"EXPORT FAILED: {type(exc).__name__}: {exc}")
        sys.exit(1)
