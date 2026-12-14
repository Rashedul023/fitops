# FitOps AWS cost log (trainee-30251)

How measured: AWS Cost Explorer, UnblendedCost, filtered by tag Owner=trainee-30251.
Costs without that tag (for example data transfer, public IPv4) are not included, so the real total can be slightly higher.
Cost data arrives 8–24 h late; the last day is usually incomplete.

Command:

    aws ce get-cost-and-usage --region us-east-1 --time-period Start=2026-12-01,End=<tomorrow> \
      --granularity DAILY --metrics UnblendedCost \
      --filter '{"Tags":{"Key":"Owner","Values":["trainee-30251"]}}'

## Month to date (checked Mon 14 Dec 2026, 16:45)

| Service | USD |
| --- | --- |
| EC2 - Other (EBS volume) | 0.298 |
| EC2 - Compute (t3a.medium) | 0.198 |
| ECR | 0.003 |
| S3 | 0.001 |
| SNS, EventBridge Scheduler | 0.000 |
| **Total** | **0.500** |

## Per day

| Date | USD | What was running |
| --- | --- | --- |
| 01–03 Dec | 0.000 | nothing yet |
| 04 Dec | 0.0001 | S3 data-raw test |
| 05–07 Dec | 0.000 | weekend, nothing |
| 08–09 Dec | 0.0004 | bootstrap: S3, ECR, SNS |
| 10 Dec | 0.160 | PROD built, destroyed and rebuilt |
| 11 Dec | 0.187 | PROD running; schedule and generator added |
| 12 Dec | 0.089 | weekend: server stopped, disk only |
| 13 Dec | 0.063 | weekend: server stopped, disk only |
| 14 Dec | not in yet | arrives within 24 h |
