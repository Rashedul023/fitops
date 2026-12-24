# FitOps — Project Plan

| | |
| --- | --- |
| Version | 1.0 · for Checkpoint 1 (Fri 4 Dec 2026) |
| Author | Md. Rashedul Islam, DevOps engineer (contractor) |
| Period | Tue 1 Dec – Wed 30 Dec 2026 · 20 working days |
| Status | Draft for approval |

This plan says **when** each piece of the platform is built and how progress is shown. **What** the business needs is in the [BRD](01-brd.md); **how** it is built is in the [Technical Specification](04-technical-specification.md). The task-level detail (70 tasks, dates, estimates, Redmine numbers) is in the [WBS workbook](wbs.xlsx), and Redmine is the live record.

## 1. Calendar and milestones

Working days are Monday to Friday. There is no work on Wed 16 Dec (Victory Day) or Fri 25 Dec (Christmas Day).

| Day | Date | Milestone | What the client sees |
| --- | --- | --- | --- |
| 1 | Tue 1 Dec | Kickoff | Application chosen, private repository ready |
| 4 | Fri 4 Dec | **Checkpoint 1 · Plan approved** | FitOps running locally; BRD, WBS, Project Plan, Technical Specification v1; Redmine plan; Databricks data path tested once |
| 9 | Fri 11 Dec | **Checkpoint 2 · Platform live** | FitOps in DEV and PROD, both built from code; a full `terraform destroy` and rebuild with no manual step; nightly stop |
| 13 | Fri 18 Dec | **Checkpoint 3 · Safe changes, visible health** | One-service change through Jenkins and Flux to PROD after approval, with rollback; dashboards, SLO, alerts by email |
| 17 | Thu 24 Dec | **Checkpoint 4 · Ready for handover** | Daily business report; backups and recovery drills; security review; Cost Report; Operations Runbook; final Technical Specification |
| 18 | Mon 28 Dec | Feature freeze | Only fixes from Checkpoint 4 feedback after this point |
| 19 | Tue 29 Dec | Final freeze | Release declaration and tag `v1.0-final`; slides ready |
| 20 | Wed 30 Dec | Final presentation | Live demo, everything on AWS destroyed with proof, reflection |

## 2. Work breakdown

One Epic per week, ending at its checkpoint. Each Story is one visible result, usually one day of work. Each Task is 8 hours or less and lists its evidence in "Done when".

**Checkpoint rule (from Week 2).** Everything a checkpoint shows is finished **before the checkpoint day**: Monday to Thursday for Checkpoints 2 and 3, Monday to Wednesday for Checkpoint 4 (Thursday 24 Dec). The checkpoint day itself holds the evidence page, the demo rehearsal and work that the checkpoint does not depend on (schedules, extra monitoring, documents for later), so a problem found that morning can still be fixed. Week 1 keeps its original plan.

| Week | Days | Epic | Checkpoint | Stories | Tasks | Planned h |
| --- | --- | --- | --- | --- | --- | --- |
| W1 | 1–4 | Plan the engagement and run FitOps locally | Fri 4 Dec | 4 | 20 | 28 |
| W2 | 5–9 | Put FitOps live in DEV and PROD from code | Fri 11 Dec (work done by Thu 10) | 5 | 17 | 38 |
| W3 | 10–13 | Release changes safely and see every service's health | Fri 18 Dec (work done by Thu 17) | 4 | 14 | 32 |
| W4 | 14–17 | Protect the data, report the business and document it | Thu 24 Dec (work done by Wed 23) | 3 | 11 | 25.5 |
| W5 | 18–20 | Freeze the release and hand over | Wed 30 Dec | 2 | 9 | 19 |
| | | **Total** | | **18** | **71** | **142.5** |

The planned hours leave room on each day for the daily Redmine update, study and review; no day is planned above 8.5 hours. Redmine tasks are created each day from the WBS workbook.

### 2.1 Day by day

| Day | Date | Story | Main tasks | h |
| --- | --- | --- | --- | --- |
| 1 | Tue 1 Dec | 1.1 Application chosen and repository ready | Read the handbook and guidelines; register the app; private repo; first commit | 5.5 |
| 2 | Wed 2 Dec | 1.2 FitOps runs on my machine | Local run; JWT secret from the environment; five Dockerfiles; Docker Compose | 8.5 |
| 3 | Thu 3 Dec | 1.3 Plan written and tracked in Redmine | BRD; decision records DR-1 to DR-15; architecture diagram; Technical Specification v1; Project Plan; WBS | 8 |
| 4 | Fri 4 Dec | 1.4 Ready for Checkpoint 1 | **Checkpoint 1.** Databricks account and data path test; AWS access; repo standards; CP1 evidence | 6 |
| 5 | Mon 7 Dec | 2.1 DEV VM built from code | Vagrantfile and `provision.sh` (automatic); `setup-dev.sh` (by hand inside a fresh VM); `install-k3s-flux.sh` and Flux in DEV | 8 |
| 6 | Tue 8 Dec | 2.2 FitOps as Kubernetes code and running in DEV | Kustomize base and ingress; PostgreSQL and Redis StatefulSets; overlays; FitOps verified in DEV | 8 |
| 7 | Wed 9 Dec | 2.3 AWS foundation built from code | Terraform bootstrap stack; network; IAM roles with the permissions boundary | 8 |
| 8 | Thu 10 Dec | 2.4 FitOps live in PROD and rebuildable | EC2 with cloud-init; External Secrets; images to ECR and deploy; full rebuild proof; tag check | 8 |
| 9 | Fri 11 Dec | 2.5 Checkpoint 2 passed; PROD on a schedule | **Checkpoint 2.** Evidence page and demo; evening stop and morning start; data generator; runbook and decision records | 6 |
| 10 | Mon 14 Dec | 3.1 Every change built, tested and scanned | Jenkins in the DEV VM as code; Jenkinsfile with tests, build, Trivy gate, push | 8 |
| 11 | Tue 15 Dec | 3.2 Approved changes reach PROD safely | Deploy to DEV; promote the same digest to PROD after approval; rolling update, rollback and autoscaling | 8 |
| – | Wed 16 Dec | Holiday | Start schedule switched off the evening before | – |
| 12 | Thu 17 Dec | 3.3 Every service's health visible with alerts | Prometheus, Alertmanager, Grafana through Flux; dashboards as code; SLO and alert rules; alert fired and resolved | 8 |
| 13 | Fri 18 Dec | 3.4 Checkpoint 3 passed; watched from outside and backed up | **Checkpoint 3.** Evidence page and demo; CloudWatch (7 days) and alarms; external probe; daily backups; CI decision record | 8 |
| 14 | Mon 21 Dec | 4.1 Daily business report working | Export job to S3 and Databricks; bundle bronze and silver; data checks and gold | 8 |
| 15 | Tue 22 Dec | 4.1 / 4.2 | Dashboard, failure email, re-run, backfill and rebuild proof; restore proven; failure drills and Recovery Plan | 8 |
| 16 | Wed 23 Dec | 4.3 Secured, costed and documented | Network policies and pod security; security review; Cost Report; Operations Runbook, final Technical Specification, all decision records | 8 |
| 17 | Thu 24 Dec | 4.3 | **Checkpoint 4.** Evidence page and demo; time to fix anything found that morning | 1.5 |
| – | Fri 25 Dec | Holiday | Start schedule switched off the evening before | – |
| 18 | Mon 28 Dec | 5.1 Final release frozen | **Feature freeze.** Fix CP4 issues; finalise decision records and the architecture as built; rehearse from a stopped platform | 8 |
| 19 | Tue 29 Dec | 5.1 Final release frozen | **Final freeze.** Release declaration and final tag; slides (8 at most); rehearsal | 7 |
| 20 | Wed 30 Dec | 5.2 Platform handed over | **Presentation.** Live demo; destroy everything on AWS with proof; reflection; close all tickets | 4 |

### 2.2 Order and dependencies

```mermaid
flowchart LR
  A[1.2 Local run and images] --> V[2.1 DEV VM from code]
  V --> B[2.2 Manifests, FitOps in DEV]
  D[2.3 Terraform foundation] --> E[2.4 PROD live and rebuildable]
  B --> E
  E --> F[2.5 Schedule and generator]
  V --> G[3.1 Jenkins CI]
  G --> H[3.2 Promotion to PROD]
  E --> I[3.3 Monitoring and alerts]
  I --> J[3.4 Outside checks and backups]
  F --> K[4.1 Business report]
  P[1.4 Databricks path tested] --> K
  J --> L[4.2 Restore and drills]
  H --> M[4.3 Security, cost, docs]
  L --> M
  M --> N[5.1 Freeze]
  N --> O[5.2 Handover and destroy]
```

The critical path runs through PROD being live on Day 8: CI promotion, monitoring, the business report and backups all need a running PROD. The DEV VM comes first in Week 2 because Jenkins, the Kubernetes manifests and every later test run on it. The data generator starts on Day 9, so about two weeks of activity exist when the report is built on Day 14.

## 3. Deliverables by checkpoint

| Checkpoint | Documents | Working evidence |
| --- | --- | --- |
| CP1 · Fri 4 Dec | BRD; Technical Specification v1 with architecture diagram; Project Plan; WBS; DR-1 to DR-15; runbook (local run) | FitOps running locally (all `/readyz` green, tests passing); WBS with all 71 tasks; Redmine Week 1 tasks; Databricks volume holds a test file and a job ran once |
| CP2 · Fri 11 Dec | Vagrantfile, `provision.sh`, `setup-dev.sh`, `install-k3s-flux.sh`; Terraform; manifests | `vagrant up` gives a ready DEV VM (and `setup-dev.sh` does the same by hand); DEV and PROD both serve FitOps; `terraform destroy` then `apply` brings PROD back with data, no manual step; tags and names checked |
| CP3 · Fri 18 Dec | Jenkinsfile; alert and SLO definitions; dashboards as code | Pipeline run: change → tests → Trivy → DEV → approval → PROD; rollback shown; Grafana dashboards; an alert fired and resolved by email |
| CP4 · Thu 24 Dec | Operations Runbook; Recovery Plan and Test Report; Cost Report; final Technical Specification; decision records for backups and the data pipeline | Daily Databricks dashboard and failure email; restore proven; failure drills; security review |
| Final · Wed 30 Dec | Release declaration; slides; reflection; all DRs final | Live demo from a stopped platform; everything on AWS destroyed with proof |

## 4. Way of working

**Redmine every day.** Each morning the day's tasks are created in Redmine from the WBS workbook, under that week's Epic and Story, and moved to In Progress with a note on what will be finished. At the end of the day time is logged on each task (never on a Story or Epic), evidence is attached, and finished tasks go to Resolved with the AI Contributed Hours filled in honestly. A Story is resolved when all its tasks are; an Epic when all its Stories are.

**Git.** One branch per Redmine Task (`feature/RM-<task #>-<name>`), commits starting `refs #<task #>`, a pull request into `main` merged with a merge commit, and the branch deleted afterwards. Pushed history is never rewritten. The full conventions are in [assumptions](assumptions.md).

**Changes after Day 9 reach PROD only through the pipeline**: Jenkins builds and scans, Flux deploys, and PROD changes only after approval. No `kubectl apply` or console changes on PROD.

## 5. Definition of done

A task is done when:

1. Its "Done when" evidence exists (screenshot, command output, link or file) and is attached to the Redmine task.
2. Its code or document is merged into `main` through a pull request.
3. Nothing it adds contains a secret, and Trivy shows no HIGH or CRITICAL finding on images it changes.
4. Any manual step it needs is either automated or written in the runbook.
5. Time and AI hours are logged on the task.

A checkpoint is done when every task in its week is resolved and the evidence page lists each deliverable with its proof.

## 6. Risks

| # | Risk | Likelihood | Impact | Response |
| --- | --- | --- | --- | --- |
| R-01 | The 4 GB PROD server runs out of memory with apps, monitoring and add-ons | Medium | High | Memory budget in the Technical Specification (requests about 1.4 GiB); limits on every pod; trim monitoring retention first |
| R-02 | The full rebuild needs a manual step nobody noticed | Medium | High | Rebuild rehearsed on Day 8 and again on Day 18 from a clean account state; every gap becomes a task |
| R-03 | PROD public IP changes after every start (no Elastic IP allowed) | Certain | Medium | `terraform output prod_url` after apply and `scripts/prod-url.sh` (finds the instance by tag) at any other time; nothing inside the system uses the public IP |
| R-04 | The laptop (16 GB) struggles running the DEV VM, Jenkins and Docker Desktop together | Medium | Medium | DEV VM sized 4 vCPU / 8 GB; Docker Desktop stopped while the VM runs |
| R-10 | Automatic Vagrant provisioning fails half-way (network, package mirror, timeout) | Medium | Medium | `provision.sh` only calls `setup-dev.sh`, which is safe to re-run; inside the VM, `sudo bash /vagrant/dev/setup-dev.sh` (or `--step NAME`) finishes or repairs the setup by hand; `--check` shows what is missing |
| R-11 | Flux is new to me and slows Week 2 | Medium | Medium | Flux lab and practice project before Day 5; test overlays with `kubectl apply -k` before handing them to Flux; fallback: Jenkins applies the same overlays through SSM, decided by Tue 8 Dec evening |
| R-05 | AWS permissions boundary blocks a needed action | Medium | Medium | AWS access tested on Day 4; IAM written on Day 7, leaving two days before CP2 to adjust |
| R-06 | Databricks Free Edition limits or token issues block the report | Low | High | Data path tested end to end on Day 4, before any pipeline work |
| R-07 | Forgotten nightly stop or leftover resources raise cost | Low | Medium | Automatic stop at 18:30; tag and cost check at CP2 and CP4; destroy with proof on Day 20 |
| R-08 | A task overruns and pushes the checkpoint | Medium | Medium | Must-haves first in each week; "nice to have" items dropped before a checkpoint slips; Redmine shows the slip on the day it happens |
| R-09 | A secret leaks into git | Low | High | `.env` in `.gitignore`; secrets only in Parameter Store; secret scan in the pipeline; leaked key rotated immediately |

## 7. Cost plan

PROD runs only in working hours (09:00–18:30, weekdays), which keeps the project at **about $7**; left running 24/7 from 10 to 30 Dec it would be about $17. *As built (23 Dec): 07:45–19:30 (DR-35); measured about $3.86 to 22 Dec, about $6.60 to handover ([Cost Report](05-cost-report.md)).* The detailed estimate is in section 14 of the Technical Specification. Cost is checked against Cost Explorer at CP2 and CP4, and the Cost Report at CP4 replaces the estimate with real figures. Everything on AWS is destroyed on Day 20.

## 8. Communication

| What | When | Where |
| --- | --- | --- |
| Daily progress and blockers | Every working day | Redmine notes and time log |
| Checkpoint review | Days 4, 9, 13, 17 | Evidence page in the repository, live demo |
| Questions to the engineering lead | As they come up, with what was tried | Redmine note on the task |
| Incidents in PROD | When they happen | Redmine Incident, linked to the Story |
| Final presentation | Day 20 | Slides and live demo |

## 9. Change control

This plan is v1. Changes to scope or dates are made in Redmine first (the WBS workbook is updated to match), noted with the reason, and shown at the next checkpoint. A change that affects a must-have or a checkpoint date is raised with the engineering lead before it is made. Nothing new is added after the feature freeze on Mon 28 Dec.
