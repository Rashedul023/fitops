# Databricks notebook source
# MAGIC %md
# MAGIC ### Gold (#660686): the daily business report
# MAGIC `daily_kpis`, `revenue_by_plan`, `class_utilisation` in `<prefix>_gold`, rebuilt from silver
# MAGIC for every day up to `run_date`. No member names, e-mails or phone numbers anywhere.

# COMMAND ----------

dbutils.widgets.text("run_date", "")
dbutils.widgets.text("catalog", "workspace")
dbutils.widgets.text("schema_prefix", "fitops")   # schemas fitops_raw, _bronze, _silver, _gold
dbutils.widgets.text("volume", "landing")       # volume in <prefix>_raw

# COMMAND ----------

from fitops_common import build_gold, get_params, gold, use_schema

p = get_params(dbutils)
use_schema(spark, p)
build_gold(spark, p["run_date"])
display(spark.table(gold("daily_kpis")).orderBy("date", ascending=False).limit(7))
