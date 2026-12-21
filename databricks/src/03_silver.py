# Databricks notebook source
# MAGIC %md
# MAGIC ### Silver (#660685): typed, one row per business id, kept current with MERGE
# MAGIC New ids are inserted; a known id is updated only when its `updated_at` is newer.
# MAGIC Running the same day twice therefore inserts 0 and updates 0 the second time.

# COMMAND ----------

dbutils.widgets.text("run_date", "")
dbutils.widgets.text("catalog", "workspace")
dbutils.widgets.text("schema_prefix", "fitops")   # schemas fitops_raw, _bronze, _silver, _gold
dbutils.widgets.text("volume", "landing")       # volume in <prefix>_raw

# COMMAND ----------

from fitops_common import get_params, merge_silver, use_schema

p = get_params(dbutils)
use_schema(spark, p)
result = merge_silver(spark, p["run_date"])
print(f"silver MERGE for {p['run_date']} into {p['catalog']}.{p['schema_prefix']}_silver:")
for table, r in result.items():
    print(f"  {table:<14} inserted {r['inserted']:>5}  updated {r['updated']:>5}  rows now {r['rows']:>6}")
