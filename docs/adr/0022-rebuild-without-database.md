# DR-22 · A full PROD rebuild comes back without the database (until Week 4)

**Status:** Superseded by DR-32 (Tue 22 Dec 2026) · Fri 11 Dec 2026 · Changes TSD v1.0 (rebuild keeps the data) · Temporary

**Problem.** `terraform destroy` on the prod stack deletes the EC2 server and its EBS disk, so the PostgreSQL data is gone. The TSD planned that a rebuilt server restores the latest backup from S3 when its database is empty (restore-if-empty), but the backup job is only built in Week 4.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Accept the gap until restore-if-empty is built, and say so everywhere** (chosen) | Honest; the rebuild of everything else is already proven; no half-built backup | A full rebuild before Week 4 loses the data |
| Keep the database on a separate EBS volume outside the prod stack | Data survives a rebuild | A second volume to manage and attach; against "one server, one disk"; still no backup if the volume is lost |
| Back up and restore by hand before and after each rebuild | Data kept | A manual step, which breaks "nothing built by hand" |

**Decision.** Until #660689 (restore-if-empty) is done, a full rebuild comes back with an empty database. A stop and start keeps the data (the disk is kept). The evidence page, the runbook (section 4.9) and #660653 say this openly.

**Why.** A visible, temporary gap is better than a manual step or an extra disk that the backup will make unnecessary.

**Consequences.** No full rebuild of PROD is planned before Week 4, so the generator's data builds up for the report. This DR is superseded when restore-if-empty works.
