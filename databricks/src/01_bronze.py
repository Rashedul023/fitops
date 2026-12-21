# Databricks notebook source
# MAGIC %md
# MAGIC ### Bronze (#660685): load one day's files from the volume, exactly as exported
# MAGIC Every column is kept as text, plus `_run_date`, `_source_file` and `_ingested_at`.
# MAGIC Loading the same day again replaces only that day's rows (no duplicates).

# COMMAND ----------

# Defaults for a run by hand; a job run passes its own values
dbutils.widgets.text("run_date", "")
dbutils.widgets.text("catalog", "workspace")
dbutils.widgets.text("schema_prefix", "fitops")   # schemas fitops_raw, _bronze, _silver, _gold
dbutils.widgets.text("volume", "landing")       # volume in <prefix>_raw

# COMMAND ----------

from fitops_common import get_params, load_bronze, use_schema

p = get_params(dbutils)
use_schema(spark, p)
counts = load_bronze(spark, p["base"], p["run_date"])
print(f"bronze loaded for {p['run_date']} from {p['base']} into {p['catalog']}.{p['schema_prefix']}_bronze:")
for table, n in counts.items():
    print(f"  {table:<14} {n:>6} rows")
