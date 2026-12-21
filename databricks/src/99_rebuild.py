# Databricks notebook source
# MAGIC %md
# MAGIC ### Rebuild silver and gold from bronze (#660687)
# MAGIC Proof that raw data is enough to rebuild the report: remembers today's gold totals,
# MAGIC drops silver and gold, replays every good day from bronze in order, rebuilds gold and
# MAGIC compares. With `reload_bronze = yes` bronze is first reloaded from the volume files.

# COMMAND ----------

dbutils.widgets.text("run_date", "")
dbutils.widgets.text("catalog", "workspace")
dbutils.widgets.text("schema_prefix", "fitops")   # schemas fitops_raw, _bronze, _silver, _gold
dbutils.widgets.text("volume", "landing")       # volume in <prefix>_raw
dbutils.widgets.dropdown("reload_bronze", "no", ["no", "yes"])

# COMMAND ----------

from fitops_common import TABLES, bronze, build_gold, get_params, gold, load_bronze, merge_silver, silver, use_schema

p = get_params(dbutils)
use_schema(spark, p)
totals_sql = "SELECT sum(revenue_bdt) AS revenue, sum(new_members) AS new_members, sum(bookings) AS bookings, sum(check_ins) AS check_ins FROM " + gold("daily_kpis")
before = spark.sql(totals_sql).first().asDict()
print("gold before:", before)

# the days that passed all checks, oldest first
good_days = [r[0].isoformat() for r in spark.sql(
    f"SELECT run_date FROM {bronze('check_results')} GROUP BY run_date HAVING bool_and(ok) ORDER BY run_date").collect()]
print("good days:", good_days)

for t in TABLES:
    spark.sql(f"DROP TABLE IF EXISTS {silver(t)}")
for t in ("daily_kpis", "revenue_by_plan", "class_utilisation"):
    spark.sql(f"DROP TABLE IF EXISTS {gold(t)}")

for day in good_days:
    if dbutils.widgets.get("reload_bronze") == "yes":
        load_bronze(spark, p["base"], day)
    merge_silver(spark, day)
    print("replayed", day)
build_gold(spark, p["run_date"])

after = spark.sql(totals_sql).first().asDict()
print("gold after: ", after)
if before != after:
    raise RuntimeError(f"rebuild differs: before {before}, after {after}")
print("REBUILD OK: silver and gold rebuilt from bronze give the same report")
