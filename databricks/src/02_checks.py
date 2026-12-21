# Databricks notebook source
# MAGIC %md
# MAGIC ### Data checks (#660686): wrong data never reaches silver or the report
# MAGIC Rows match the manifest, no duplicate ids, required fields present and well formed,
# MAGIC no dates after the run day, amounts not negative, statuses from the known lists,
# MAGIC payment total matches the manifest, the day is not empty. Any failure fails the job,
# MAGIC so silver and gold are not touched and the failure e-mail goes out.

# COMMAND ----------

dbutils.widgets.text("run_date", "")
dbutils.widgets.text("catalog", "workspace")
dbutils.widgets.text("schema_prefix", "fitops")   # schemas fitops_raw, _bronze, _silver, _gold
dbutils.widgets.text("volume", "landing")       # volume in <prefix>_raw

# COMMAND ----------

from fitops_common import get_params, run_checks, save_checks, use_schema

p = get_params(dbutils)
use_schema(spark, p)
results = run_checks(spark, p["run_date"])
display(save_checks(spark, p["run_date"], results).orderBy("ok", "table"))

failed = [r for r in results if not r[2]]
print(f"{len(results) - len(failed)} of {len(results)} checks passed for {p['run_date']}")
if failed:
    raise RuntimeError("DATA CHECKS FAILED for " + p["run_date"] + ": " +
                       "; ".join(f"{t}: {c} ({d})" for t, c, _, d in failed))
