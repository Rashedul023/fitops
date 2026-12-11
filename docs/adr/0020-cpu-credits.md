# DR-20 · Unlimited CPU credits for the PROD server

**Status:** Accepted · Fri 11 Dec 2026

**Problem.** On the first PROD boot the server ran at about 20 % CPU (80 % steal, CloudWatch `CPUCreditBalance` = 0 for 70 min). Image pulls took 6 min and the liveness probe killed PostgreSQL during its first setup. A t3a in **standard** credit mode starts with **zero** credits, so every new server and every rebuild starts throttled.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Unlimited credits** (chosen) | Full CPU on first boot and rebuild; the AWS default for t3a | Extra charge only for use above the 20 % baseline (24 h average), about $0.05 per vCPU-hour |
| Standard credits | Never an extra charge | Each new server is capped at 20 %; boots and rebuilds slow and flaky |
| Fewer replicas on first boot | Less CPU needed | Drops the 2-replica PROD design; still slow |

**Decision.** `credit_specification { cpu_credits = "unlimited" }` in `ec2.tf`, changed in place.

**Why.** A server that must rebuild itself needs full CPU at boot; the extra cost is a few cents per rebuild.

**Consequences.** The cost report watches `CPUSurplusCreditsCharged`. The server is stopped every evening, which also keeps the 24 h average low.
