"""Shared code of the fitops-daily job (#660685, #660686). The notebooks only call these functions.

Medallion layers, one schema per layer (the Day 4 layout, #659849), e.g. with prefix "fitops":
  workspace.fitops_raw     volume "landing": the files the PROD export pushes (<table>/date=D/...)
  workspace.fitops_bronze  <table>: the day's files exactly as exported, every column as text +
                           _run_date, _source_file, _ingested_at. Re-loading a day replaces only
                           that day. Also manifests (the delivery notes) and check_results (one
                           row per data check and day: the proof, and what the dashboard shows).
  workspace.fitops_silver  <table>: typed, one row per business id, kept current with MERGE.
  workspace.fitops_gold    daily_kpis, revenue_by_plan, class_utilisation: the report.

Order in the job: bronze -> checks -> silver -> gold. The checks run BEFORE silver, so a broken
day never reaches silver or gold (change from the plan, where checks came after silver).
"""
from __future__ import annotations

import json
import re

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F
from pyspark.sql.types import StringType, StructField, StructType

TZ = "Asia/Dhaka"
EXPECTED = {   # allowed values, same lists as the CHECK constraints in the services' schema.sql
    "payments.status": ["succeeded", "failed", "refunded"],
    "bookings.status": ["booked", "attended", "cancelled"],
}

# column -> Spark type in silver (the export files carry them as text)
TABLES: dict[str, dict] = {
    "members": {
        "types": {"id": "bigint", "created_at": "timestamp", "updated_at": "timestamp"},
        "required": ["id", "created_at", "updated_at"],
    },
    "plans": {   # a small price list, exported whole every day (no updated_at)
        "types": {"id": "bigint", "code": "string", "name": "string", "duration_days": "int",
                  "price": "decimal(10,2)", "currency": "string"},
        "required": ["id", "code", "name", "duration_days", "price"],
    },
    "subscriptions": {
        "types": {"id": "bigint", "member_id": "bigint", "plan_id": "bigint", "start_date": "date",
                  "end_date": "date", "created_at": "timestamp", "updated_at": "timestamp"},
        "required": ["id", "member_id", "plan_id", "start_date", "end_date", "created_at", "updated_at"],
    },
    "payments": {
        "types": {"id": "bigint", "member_id": "bigint", "subscription_id": "bigint",
                  "amount": "decimal(10,2)", "currency": "string", "status": "string",
                  "method": "string", "created_at": "timestamp", "updated_at": "timestamp"},
        "required": ["id", "member_id", "amount", "currency", "status", "created_at", "updated_at"],
    },
    "sessions": {
        "types": {"id": "bigint", "title": "string", "trainer_id": "bigint", "starts_at": "timestamp",
                  "duration_min": "int", "capacity": "int", "location": "string",
                  "created_at": "timestamp", "updated_at": "timestamp"},
        "required": ["id", "title", "starts_at", "duration_min", "capacity", "created_at", "updated_at"],
    },
    "bookings": {
        "types": {"id": "bigint", "session_id": "bigint", "member_id": "bigint", "status": "string",
                  "checked_in_at": "timestamp", "created_at": "timestamp", "updated_at": "timestamp"},
        "required": ["id", "session_id", "member_id", "status", "created_at", "updated_at"],
    },
}


# ------------------------------------------------------------------ parameters

PARAMS = ("run_date", "catalog", "schema_prefix", "volume")
_LAYER = {"bronze": "fitops_bronze", "silver": "fitops_silver", "gold": "fitops_gold"}   # set by use_schema


def get_params(dbutils) -> dict:
    """Job parameters (Databricks passes them to every notebook task as widgets)."""
    p = {k: dbutils.widgets.get(k).strip() for k in PARAMS}
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", p["run_date"]):
        raise ValueError(f"run_date must look like 2026-12-21, got {p['run_date']!r}")
    for k in PARAMS[1:]:
        if not re.fullmatch(r"[A-Za-z0-9_]+", p[k]):
            raise ValueError(f"{k} must be a plain name, got {p[k]!r}")
    p["base"] = f"/Volumes/{p['catalog']}/{p['schema_prefix']}_raw/{p['volume']}"
    return p


def use_schema(spark: SparkSession, p: dict) -> None:
    """Points bronze(), silver() and gold() at <catalog>.<prefix>_<layer>."""
    spark.sql(f"USE CATALOG `{p['catalog']}`")
    for layer in _LAYER:
        _LAYER[layer] = f"{p['catalog']}.{p['schema_prefix']}_{layer}"


def bronze(name: str) -> str:
    return f"{_LAYER['bronze']}.{name}"


def silver(name: str) -> str:
    return f"{_LAYER['silver']}.{name}"


def gold(name: str) -> str:
    return f"{_LAYER['gold']}.{name}"


def local_date(col: str):
    """Timestamps are stored in UTC; the gym's day is the Dhaka day."""
    return F.to_date(F.from_utc_timestamp(F.col(col), TZ))


def _replace_day(df: DataFrame, table: str, where: str, spark: SparkSession) -> None:
    """Write df as the rows of one day: the day's old rows are replaced, other days untouched."""
    if spark.catalog.tableExists(table):
        if "_run_date" not in spark.table(table).columns and "run_date" not in spark.table(table).columns:
            raise RuntimeError(f"{table} exists but has no _run_date column: it is from an earlier "
                               "layout. Rename or drop it, then run again.")
        df.write.format("delta").mode("overwrite").option("replaceWhere", where).saveAsTable(table)
    else:
        df.write.format("delta").saveAsTable(table)


# ------------------------------------------------------------------ bronze

def load_bronze(spark: SparkSession, base: str, run_date: str) -> dict:
    """Loads the day's files from the volume, exactly as exported. Returns rows per table."""
    counts = {}
    for table, spec in TABLES.items():
        path = f"{base}/{table}/date={run_date}/{table}.jsonl"
        text_schema = StructType([StructField(c, StringType()) for c in spec["types"]])
        df = (spark.read.schema(text_schema).json(path)
              .select("*", F.col("_metadata.file_path").alias("_source_file"))
              .withColumn("_run_date", F.lit(run_date).cast("date"))
              .withColumn("_ingested_at", F.current_timestamp()))
        _replace_day(df, bronze(table), f"_run_date = DATE'{run_date}'", spark)
        counts[table] = spark.table(bronze(table)).where(F.col("_run_date") == run_date).count()

    # the manifest: one row per table, kept with the data it describes
    with open(f"{base}/_manifests/date={run_date}/_manifest.json") as fh:
        manifest = json.load(fh)
    rows = []
    for table, info in manifest["tables"].items():
        ok = info.get("by_status", {}).get("succeeded", {})
        rows.append((table, int(info["rows"]), info["sha256"], ok.get("amount"), manifest.get("empty_reason") or ""))
    mdf = (spark.createDataFrame(rows, "table string, rows bigint, sha256 string, succeeded_amount string, empty_reason string")
           .withColumn("_run_date", F.lit(run_date).cast("date"))
           .withColumn("manifest_json", F.lit(json.dumps(manifest))))
    _replace_day(mdf, bronze("manifests"), f"_run_date = DATE'{run_date}'", spark)
    return counts


def typed_day(spark: SparkSession, table: str, run_date: str) -> DataFrame:
    """The day's bronze rows cast to their real types. A value that cannot be cast becomes NULL,
    which the 'required fields' check then catches."""
    types = TABLES[table]["types"]
    return (spark.table(bronze(table)).where(F.col("_run_date") == run_date)
            .select(*[F.expr(f"try_cast(`{c}` AS {t})").alias(c) for c, t in types.items()]))


# ------------------------------------------------------------------ data checks

def run_checks(spark: SparkSession, run_date: str) -> list[tuple]:
    """Every check gives (table, check, ok, detail). Stored in bronze check_results; any failure stops the job."""
    results: list[tuple] = []

    def add(table, check, ok, detail=""):
        results.append((table, check, bool(ok), str(detail)))

    manifest = {r["table"]: r for r in spark.table(bronze("manifests")).where(F.col("_run_date") == run_date).collect()}
    if not manifest:
        add("*", "manifest present", False, "no _manifest.json loaded for this day")
        return results

    # the end of the run day in UTC: nothing can be created after it
    day_end_utc = F.to_utc_timestamp(F.date_add(F.lit(run_date).cast("date"), 1).cast("timestamp"), TZ)
    total = 0
    for table, spec in TABLES.items():
        day = typed_day(spark, table, run_date)
        n = day.count()
        if table != "plans":
            total += n
        m = manifest.get(table)
        add(table, "rows match the manifest", m is not None and m["rows"] == n,
            f"bronze {n}, manifest {m['rows'] if m else 'missing'}")
        dup = n - day.select("id").distinct().count()
        add(table, "no duplicate ids in the day", dup == 0, f"{dup} duplicates")
        missing = day.where(" OR ".join(f"{c} IS NULL" for c in spec["required"])).count()
        add(table, "required fields present and well formed", missing == 0, f"{missing} bad rows")
        if "created_at" in spec["types"]:
            future = day.where((F.col("created_at") >= day_end_utc) | (F.col("updated_at") >= day_end_utc)).count()
            add(table, "no dates after the run day", future == 0, f"{future} rows")

    pay = typed_day(spark, "payments", run_date)
    add("payments", "amounts not negative", pay.where("amount < 0").count() == 0)
    bad = pay.where(~F.col("status").isin(EXPECTED["payments.status"])).count()
    add("payments", "status from the known list", bad == 0, f"{bad} rows")
    got = pay.where("status = 'succeeded'").agg(F.coalesce(F.sum("amount"), F.lit(0)).cast("decimal(12,2)")).first()[0]
    want = manifest.get("payments") and manifest["payments"]["succeeded_amount"]
    add("payments", "succeeded total matches the manifest",
        (want is None and got == 0) or (want is not None and float(got) == float(want)), f"bronze {got}, manifest {want}")

    bk = typed_day(spark, "bookings", run_date)
    bad = bk.where(~F.col("status").isin(EXPECTED["bookings.status"])).count()
    add("bookings", "status from the known list", bad == 0, f"{bad} rows")
    bad = bk.where("status = 'attended' AND checked_in_at IS NULL").count()
    add("bookings", "every attended booking has a check-in time", bad == 0, f"{bad} rows")

    sub = typed_day(spark, "subscriptions", run_date)
    bad = sub.where("end_date < start_date").count()
    add("subscriptions", "end date not before start date", bad == 0, f"{bad} rows")

    ses = typed_day(spark, "sessions", run_date)
    bad = ses.where("capacity <= 0 OR duration_min <= 0").count()
    add("sessions", "capacity and duration positive", bad == 0, f"{bad} rows")

    reason = next(iter(manifest.values()))["empty_reason"]
    add("*", "day not empty (or a reason given)", total > 0 or bool(reason),
        f"{total} changed rows" + (f", reason: {reason}" if reason else ""))
    return results


def save_checks(spark: SparkSession, run_date: str, results: list[tuple]) -> DataFrame:
    df = (spark.createDataFrame(results, "table string, check string, ok boolean, detail string")
          .withColumn("run_date", F.lit(run_date).cast("date"))
          .withColumn("checked_at", F.current_timestamp()))
    _replace_day(df, bronze("check_results"), f"run_date = DATE'{run_date}'", spark)
    return df


# ------------------------------------------------------------------ silver

def merge_silver(spark: SparkSession, run_date: str) -> dict:
    """MERGE the day into silver: insert new ids, update only rows that really changed.
    Running the same day twice updates and inserts nothing the second time."""
    out = {}
    for table, spec in TABLES.items():
        cols = list(spec["types"])
        w = Window.partitionBy("id").orderBy(F.col("updated_at").desc_nulls_last()) if "updated_at" in cols \
            else Window.partitionBy("id").orderBy(F.lit(1))
        src = (typed_day(spark, table, run_date)
               .withColumn("_rn", F.row_number().over(w)).where("_rn = 1").drop("_rn")
               .withColumn("_last_run_date", F.lit(run_date).cast("date")))
        target = silver(table)
        if not spark.catalog.tableExists(target):
            src.limit(0).write.format("delta").saveAsTable(target)
        src.createOrReplaceTempView("src")
        if "updated_at" in cols:
            changed = "s.updated_at > t.updated_at"
        else:   # plans: update when any value differs
            changed = "NOT (" + " AND ".join(f"t.{c} <=> s.{c}" for c in cols) + ")"
        m = spark.sql(f"""
            MERGE INTO {target} t
            USING src s
            ON t.id = s.id
            WHEN MATCHED AND {changed} THEN UPDATE SET *
            WHEN NOT MATCHED THEN INSERT *
        """).first()
        out[table] = {"inserted": int(m["num_inserted_rows"]), "updated": int(m["num_updated_rows"])}
        rows = spark.table(target).count()
        ids = spark.table(target).select("id").distinct().count()
        if rows != ids:
            raise RuntimeError(f"{target}: {rows - ids} duplicate ids after MERGE")
        out[table]["rows"] = rows
    return out


# ------------------------------------------------------------------ gold

def build_gold(spark: SparkSession, run_date: str) -> None:
    """Gold is recomputed from silver for every day up to the newest day in silver (tiny data, always correct,
    the same result however often it runs)."""
    S = {t: silver(t) for t in TABLES}
    ld = lambda c: f"to_date(from_utc_timestamp({c}, '{TZ}'))"   # noqa: E731
    # end of the report: the newest day in silver, or run_date if later. A backfill of an older
    # day must never cut the newer days off the report (#660687).
    newest = spark.sql(f"""
        SELECT max(d) FROM (
          SELECT max({ld('created_at')}) AS d FROM {S['members']}
          UNION ALL SELECT max({ld('created_at')}) FROM {S['payments']}
          UNION ALL SELECT max({ld('updated_at')}) FROM {S['bookings']})
    """).first()[0]
    end = max(run_date, str(newest)) if newest else run_date
    rd = f"DATE'{end}'"
    spark.sql(f"""
        CREATE OR REPLACE TABLE {gold('daily_kpis')} AS
        WITH days AS (
          SELECT explode(sequence(least((SELECT min({ld('created_at')}) FROM {S['members']}), {rd}), {rd})) AS date
        ),
        pay AS (SELECT {ld('created_at')} AS date,
                       sum(CASE WHEN status = 'succeeded' THEN amount END) AS revenue_bdt,
                       count_if(status = 'succeeded') AS payments,
                       count_if(status = 'failed') AS failed_payments
                FROM {S['payments']} GROUP BY 1),
        mem AS (SELECT {ld('created_at')} AS date, count(*) AS new_members FROM {S['members']} GROUP BY 1),
        act AS (SELECT d.date, count(DISTINCT s.member_id) AS active_memberships
                FROM days d JOIN {S['subscriptions']} s ON d.date BETWEEN s.start_date AND s.end_date
                GROUP BY 1),
        bkd AS (SELECT {ld('created_at')} AS date, count(*) AS bookings FROM {S['bookings']} GROUP BY 1),
        cxl AS (SELECT {ld('updated_at')} AS date, count(*) AS cancellations
                FROM {S['bookings']} WHERE status = 'cancelled' GROUP BY 1),
        chk AS (SELECT {ld('checked_in_at')} AS date, count(*) AS check_ins
                FROM {S['bookings']} WHERE checked_in_at IS NOT NULL GROUP BY 1),
        att AS (SELECT {ld('s.starts_at')} AS date,
                       count_if(b.status = 'attended') AS attended,
                       count(*) AS booked_for_held_classes
                FROM {S['bookings']} b JOIN {S['sessions']} s ON s.id = b.session_id
                WHERE b.status <> 'cancelled' AND s.starts_at < current_timestamp()
                GROUP BY 1)
        SELECT d.date,
               coalesce(pay.revenue_bdt, 0)         AS revenue_bdt,
               coalesce(pay.payments, 0)            AS payments,
               coalesce(pay.failed_payments, 0)     AS failed_payments,
               coalesce(mem.new_members, 0)         AS new_members,
               coalesce(act.active_memberships, 0)  AS active_memberships,
               coalesce(bkd.bookings, 0)            AS bookings,
               coalesce(cxl.cancellations, 0)       AS cancellations,
               coalesce(chk.check_ins, 0)           AS check_ins,
               round(att.attended / nullif(att.booked_for_held_classes, 0), 3) AS attendance_rate
        FROM days d
        LEFT JOIN pay USING (date) LEFT JOIN mem USING (date) LEFT JOIN act USING (date)
        LEFT JOIN bkd USING (date) LEFT JOIN cxl USING (date) LEFT JOIN chk USING (date)
        LEFT JOIN att USING (date)
        ORDER BY d.date
    """)
    spark.sql(f"""
        CREATE OR REPLACE TABLE {gold('revenue_by_plan')} AS
        SELECT {ld('p.created_at')} AS date,
               coalesce(pl.code, 'unknown') AS plan_code,
               coalesce(pl.name, 'Unknown') AS plan_name,
               count(*)                     AS payments,
               sum(p.amount)                AS revenue_bdt
        FROM {S['payments']} p
        LEFT JOIN {S['subscriptions']} s ON s.id = p.subscription_id
        LEFT JOIN {S['plans']} pl ON pl.id = s.plan_id
        WHERE p.status = 'succeeded' AND {ld('p.created_at')} <= {rd}
        GROUP BY 1, 2, 3
        ORDER BY 1, 2
    """)
    spark.sql(f"""
        CREATE OR REPLACE TABLE {gold('class_utilisation')} AS
        SELECT {ld('s.starts_at')} AS date,
               date_format(from_utc_timestamp(s.starts_at, '{TZ}'), 'HH:mm') AS slot,
               s.id AS session_id,
               s.title,
               s.capacity,
               count_if(b.status <> 'cancelled') AS booked,
               count_if(b.status = 'attended')   AS attended,
               round(count_if(b.status <> 'cancelled') / s.capacity, 3) AS fill_rate
        FROM {S['sessions']} s
        LEFT JOIN {S['bookings']} b ON b.session_id = s.id
        WHERE {ld('s.starts_at')} <= {rd}
        GROUP BY 1, 2, 3, 4, 5
        ORDER BY 1, 2
    """)
