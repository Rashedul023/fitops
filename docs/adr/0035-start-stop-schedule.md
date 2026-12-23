# DR-35 · PROD runs only on working days, 07:45 to 19:30 (EventBridge Scheduler)

**Status:** Accepted · Wed 23 Dec 2026 (in use since 10 Dec) · Task #660696 · Records a decision already in the code (`infra/terraform/prod/scheduler.tf`, runbook 4.7)

**Problem.** PROD is one EC2 server that bills by the hour. It is used during office hours on working days (08:00 to 19:00 Dhaka), but nothing stops it on its own, so it would also bill every night and weekend.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **EventBridge Scheduler: start Mon to Fri 07:45, stop every day 19:30, in Terraform** (chosen) | No server or code to run; free; in Git with the rest of PROD; a switch for holidays and late work | The public IP changes at every start; nothing runs while stopped; a single holiday needs a manual switch |
| Run 24/7 | Always reachable; fixed address while running | About $24.40 a month instead of about $12.70 (Cost Report) |
| AWS Instance Scheduler solution | Many schedules and accounts | A whole CloudFormation solution with DynamoDB, too much for one server |
| Cron inside the server | Simple | Can stop the server but cannot start it again |

**Decision.**
- Schedule group `trainee-30251-fitops-schedules`, time zone Asia/Dhaka, role `trainee-30251-fitops-role-scheduler` (start and stop only, for my tagged server).
- Start `cron(45 7 ? * MON-FRI *)`, stop `cron(30 19 * * ? *)`. The stop runs every day, so a server started by hand on a weekend is stopped too.
- Switches in Terraform: `holiday = true` skips the next start; `schedules_enabled = false` turns both off for late work.
- The daily jobs fit inside the running window: generator hourly 09:00 to 18:00, export 18:30, backup 18:45, restore test 19:00, then the stop at 19:30. The outside probe runs only 08:00 to 19:25.

**Why.** It is the cheapest working option, needs no extra software and is code like the rest of PROD. Measured saving: about $11.70 a month, 48% (Cost Report, section 4).

**Consequences.**
- The address changes every morning: use `scripts/prod-url.sh`; nothing depends on the IP (DR-15).
- No alerts while the server is stopped (19:30 to 07:45); that is planned downtime, not an outage.
- After a start, FitOps is back in 2 to 4 min. For an early event (demo on 29 Dec, 08:00), start the server by hand earlier (runbook 4.7).
- Every weekend or holiday stop is noted on Redmine.
