# FitOps cost log

What FitOps costs on AWS, measured with Cost Explorer. The account is **shared** with other trainees, so every query filters on the tag **`Owner=trainee-30251`**. The full Cost Report: [05-cost-report.md](05-cost-report.md) (#660694).

## How the numbers are taken

Laptop, Git Bash (Cost Explorer only answers in `us-east-1`; data lags about one day):

```bash
export AWS_PROFILE=fitops MSYS_NO_PATHCONV=1
F='{"Tags":{"Key":"Owner","Values":["trainee-30251"]}}'
END=$(date -d tomorrow +%F)

# per day
aws ce get-cost-and-usage --region us-east-1 --time-period Start=2026-12-01,End=$END \
  --granularity DAILY --metrics UnblendedCost --filter "$F" \
  --query 'ResultsByTime[].[TimePeriod.Start,Total.UnblendedCost.Amount]' --output text

# per service
aws ce get-cost-and-usage --region us-east-1 --time-period Start=2026-12-01,End=$END \
  --granularity MONTHLY --metrics UnblendedCost --filter "$F" \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[].[Keys[0],Metrics.UnblendedCost.Amount]' --output text
```

**Limit of this method:** only costs that carry the `Owner` tag are counted. Charges AWS doesn't tag per resource, such as the public IPv4 address (about $0.005 per hour while PROD runs) and data transfer, are not in these numbers. Their size is checked in the Cost Report.

## Entries

### 13 Dec 2026 (#660694)

- **About $0.50** from 1 to 13 Dec: EBS disk about $0.30, EC2 about $0.20, ECR and S3 almost nothing.
- Running day: $0.16–0.19. Stopped weekend day: $0.06–0.09 (only the disk). The start/stop schedule saves money.

### 18 Dec 2026, for Checkpoint 3 (#660694)

**Total 1–17 Dec: $1.77**

Per service:

| Service | Cost (USD) | What it is |
| --- | --- | --- |
| EC2 compute | 1.02 | The t3a.medium server, only while it runs (07:45–19:30 on working days) |
| EC2 - Other | 0.74 | Mostly the 30 GB gp3 disk, paid every day, also when stopped |
| ECR | 0.01 | Image storage (8 repositories) |
| S3 | 0.001 | State and data buckets |
| SNS, EventBridge Scheduler | 0.00 | Alert e-mails and the start/stop schedule (free at this volume) |

Per day:

| Date | Cost (USD) | Server |
| --- | --- | --- |
| 1–9 Dec | 0.0004 | not built yet (ECR, S3 only) |
| Thu 10 Dec | 0.16 | first build, part of the day |
| Fri 11 Dec | 0.19 | part of the day |
| Sat 12 Dec | 0.09 | stopped (disk only) |
| Sun 13 Dec | 0.09 | stopped |
| Mon 14 Dec | 0.38 | full working day |
| Tue 15 Dec | 0.38 | full working day |
| Wed 16 Dec | 0.09 | stopped (Victory Day) |
| Thu 17 Dec | 0.40 | full working day |

**What it shows:**

- **A full working day costs about $0.38:** server about $0.29 (about 11.75 hours) plus the disk about $0.09.
- **A stopped day costs about $0.09**, for the disk only. Without the schedule, every day would cost about $0.68 (24 h). The schedule saves more than half.
- The rise from about $0.18 per day (10–11 Dec) to $0.38 is because those were part days. The hourly price did not change.
- Monitoring (17 Dec) and the Jenkins pipeline added **no AWS cost**: monitoring runs on the same server, and Jenkins runs in the DEV VM on the laptop.

**Forecast to handover (29 Dec):** 7 more working days × $0.38 + 5 stopped days × $0.09 ≈ **$3.10**, so about **$5 in total** for the whole project, plus the untagged items above. Everything is destroyed at handover.

### 23 Dec 2026, for the Cost Report (#660694)

- **Total 1–22 Dec: $3.47** tagged (EC2 compute 1.93, disk 1.10, CPU credits 0.42, ECR 0.02, S3 0.002), plus about $0.39 for the public IPv4 address.
- Working days since 17 Dec cost $0.43–0.51: CPU credits above the t3a baseline since the monitoring stack and the drills. Stopped days still $0.09.
- Per month: about $12.70 as scheduled, about $24.40 if run 24/7. Project total to handover: about $6.60. Details in [05-cost-report.md](05-cost-report.md).
