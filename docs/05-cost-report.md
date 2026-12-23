# 05 Cost Report

Date: 23 Dec 2026 · Ticket: #660694 · Author: Md. Rashedul Islam (trainee 30251)

What FitOps has cost so far, what it would cost per month, and what the start/stop schedule saves. All figures are from AWS Cost Explorer (unblended, USD), filtered on the tag `Owner=trainee-30251`, because the AWS account is shared. Data runs to 22 Dec; Cost Explorer lags about one day. Daily figures and the method: [cost-log.md](cost-log.md).

## 1. Summary

- **Bill so far (1–22 Dec): $3.47** tagged, plus about **$0.39** for the public IPv4 address (not tagged) = **about $3.86**.
- **Per month, as it runs now** (07:45–19:30 on working days): **about $12.70**. Running 24/7 would cost **about $24.40**. The schedule saves **about $11.70 per month (48%)**.
- **Whole project, to handover on 29 Dec: about $6.60.** Everything is destroyed at handover, so the cost then stops.
- Databricks is the free edition: $0. Jenkins and DEV run in the VM on the laptop: $0.

## 2. The bill so far (1–22 Dec)

Per service:

| Service | Cost (USD) | What it is |
|---|---|---|
| EC2 compute | 1.93 | The t3a.medium server, 78.6 running hours |
| EC2 - Other: disk | 1.10 | The 30 GB gp3 disk, paid every day, also while stopped |
| EC2 - Other: CPU credits | 0.42 | Extra CPU above the t3a baseline (8.3 vCPU-hours), since 17 Dec |
| EC2 - Other: data transfer | 0.001 | Traffic between regions; internet traffic stayed in the free allowance |
| ECR | 0.02 | Image storage, 8 repositories |
| S3 | 0.002 | State, backup and data buckets |
| CloudWatch, SNS, Lambda, EventBridge | 0.00 | Alarms, 53 alert e-mails, 335 Lambda runs, 349 scheduled runs: all inside the free tier |
| **Total (tagged)** | **3.47** | |
| Public IPv4 address (not tagged) | about 0.39 | $0.005 per hour while the server runs (78.6 h); none while stopped |

Per day (tagged):

| Days | Cost per day (USD) | Why |
|---|---|---|
| 1–9 Dec | under 0.001 | server not built yet (ECR, S3 only) |
| 10–11 Dec | 0.16–0.19 | first build, part days |
| Stopped days (12, 13, 16, 19, 20 Dec) | 0.09 | disk only |
| 14–15 Dec | 0.38 | full working day |
| 17, 18, 21, 22 Dec | 0.43–0.51 | full working day plus CPU credits: monitoring stack and the drills |

The rebuild on 22 Dec added no cost of its own: the old server was replaced by one of the same type, so the day cost the same as a normal working day.

## 3. What each part costs

Unit prices measured from the bill (ap-south-1, Mumbai):

| Item | Price | Per working day (11.75 h) | Per stopped day |
|---|---|---|---|
| t3a.medium server | $0.0246 per hour | $0.29 | $0 |
| 30 GB gp3 disk | $0.0912 per GB-month (about $2.74 per month) | $0.09 | $0.09 |
| CPU credits above baseline | $0.05 per vCPU-hour | about $0.10 (current load) | $0 |
| Public IPv4 | $0.005 per hour | $0.06 | $0 |

The t3a.medium earns CPU credits while it is quiet and spends them under load. It runs in "unlimited" mode, so when the credits run out it keeps full speed and AWS bills the extra. That started on 17 Dec, when the monitoring stack (Prometheus, Grafana) came on the same server, and peaked on 18 Dec during the drills.

## 4. Per month

A month has about 22 working days.

| Item | As run now (258 h) | 24/7 (730 h) |
|---|---|---|
| Server | 6.36 | 17.96 |
| Disk | 2.74 | 2.74 |
| CPU credits | about 2.29 | about 0 (credits earned overnight cover the day) |
| Public IPv4 | 1.29 | 3.65 |
| ECR, S3, CloudWatch | 0.03 | 0.03 |
| **Total per month (USD)** | **about 12.70** | **about 24.40** |

**Savings from the schedule: about $11.70 per month, or 48%.** Without the CPU credits it would be 57% ($10.40 against $24.40). Credits only appear when the server is busy for long stretches without a quiet night to earn them back.

The schedule is EventBridge Scheduler (start 07:45, stop 19:30 Dhaka time, working days) and is itself free.

## 5. Forecast to handover

| Period | Estimate (USD) |
|---|---|
| 1–22 Dec, measured | 3.86 (with IPv4) |
| 23–29 Dec: 4 working days, 2 stopped days, half a day on 29 Dec | about 2.70 |
| **Project total** | **about 6.60** |

After handover (`terraform destroy`), only the state bucket and the ECR images could remain if kept, which is under $0.05 per month.

## 6. Ways to spend less (not done)

| Option | Saves per month | Why not now |
|---|---|---|
| Smaller disk (30 GB to 20 GB) | about $0.90 | an EBS disk cannot be made smaller; it needs a new volume and a data move |
| Standard CPU credit mode | up to $2.30 | the server would slow down under load instead of being billed; fine only if monitoring stays off |
| ARM server (t4g.medium) | about 10% of the server cost | all images are built for amd64 only; needs multi-arch builds |
| Savings Plan or Reserved Instance | about 25–30% | needs a 1-year commitment; the project lasts three weeks |
| Spot instance | up to about 60% | it can be taken away at any time; a single server with the database is not suited |

## 7. How the figures were taken

Laptop, Git Bash, read-only; `F='{"Tags":{"Key":"Owner","Values":["trainee-30251"]}}'`, `END` = tomorrow:

```bash
# per day and per service: see cost-log.md
# per usage type, with the amount used (hours, GB-months), which gives the unit prices
aws ce get-cost-and-usage --region us-east-1 --time-period Start=2026-12-01,End=$END \
  --granularity MONTHLY --metrics UnblendedCost UsageQuantity --filter "$F" \
  --group-by Type=DIMENSION,Key=USAGE_TYPE \
  --query 'ResultsByTime[0].Groups[].[Keys[0],Metrics.UnblendedCost.Amount,Metrics.UsageQuantity.Amount,Metrics.UsageQuantity.Unit]' --output text
```

The public IPv4 address is not tagged, so it is estimated from the server hours above ($0.005 per hour). Evidence: RM-660694-01 (Cost Explorer output).
