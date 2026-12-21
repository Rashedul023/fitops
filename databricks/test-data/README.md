# Test data: a deliberately broken day

`broken-day-2026-12-20/` is a fake export for Sunday 20 Dec (no real export runs on Sundays).
It has a negative amount, an unknown payment status, a duplicate payment id, a malformed date
and a manifest that does not match the files. Running the job with `run_date=2026-12-20` must
fail at the `checks` task, leave silver and gold untouched, and send the failure e-mail (#660686).
These files go only to the Databricks volume, never to the S3 raw bucket.
