# FitOps — Work Breakdown Structure

**Version:** 2.0  
**Date:** 2026-12-04  
**Owner:** Md. Rashedul Islam (trainee 30251)  
**Source:** `docs/wbs.xlsx` (same data). Redmine is the live record.

## Timeline

| Day | Date | Event |
|---|---|---|
| 1 | Tue 01 Dec | Kickoff |
| 4 | Fri 04 Dec | Checkpoint 1 · Plan approved |
| 9 | Fri 11 Dec | Checkpoint 2 · Platform live |
| 13 | Fri 18 Dec | Checkpoint 3 · Safe changes, visible health |
| 17 | Thu 24 Dec | Checkpoint 4 + final freeze by 17:00 · tag, declaration, slides |
| 18 | Mon 28 Dec | Presentation day 1 (Mon 28) · platform back up |
| 19 | Tue 29 Dec | Presentation day 2 (Tue 29) · destroy · clean-up proof · reflection |

19 working days. Holidays Wed 16 Dec and Fri 25 Dec (PROD stopped before both). No project work on 30 Dec.

## Summary

| Week | Epic | Checkpoint | Tasks | Planned h |
|---|---|---|---|---|
| W1 | Plan the engagement and run FitOps locally | Day 4 (Fri 04 Dec) | 20 | 28 |
| W2 | Put FitOps live in DEV and PROD from code | Day 9 (Fri 11 Dec) | 17 | 38 |
| W3 | Release changes safely and see every service's health | Day 13 (Fri 18 Dec) | 14 | 32 |
| W4 | Protect the data, report the business, document and freeze | Day 17 (Thu 24 Dec) | 15 | 30 |
| W5 | Present and hand over | Day 19 (Tue 29 Dec) | 5 | 6.5 |
| **Total** | | | **71** | **134.5** |

## W1 · Plan the engagement and run FitOps locally

Goal: FitOps runs on my machine and the plan is approved at Checkpoint 1. Redmine #658991.

### 1.1 Application chosen and repository ready (#658995)

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 1.1.1 | Study the handbook and the four guidelines | 1 | Tue 01 Dec | 3 | Resolved | #659001 |
| 1.1.2 | Register Gym / Fitness Management in the selection sheet | 1 | Tue 01 Dec | 0.5 | Resolved | #659004 |
| 1.1.3 | Create the private repository and add the engineering lead | 1 | Tue 01 Dec | 0.5 | Resolved | #659007 |
| 1.1.4 | Push the clean first commit of application code | 1 | Tue 01 Dec | 1.5 | Resolved | #659009 |

### 1.2 FitOps runs on my machine (#659100)

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 1.2.1 | Run FitOps locally and record the steps | 2 | Wed 02 Dec | 1 | Resolved | #659104 |
| 1.2.2 | Require JWT_SECRET from the environment in every service | 2 | Wed 02 Dec | 1 | Resolved | #659107 |
| 1.2.3 | Write Dockerfiles for the three FastAPI services | 2 | Wed 02 Dec | 2 | Resolved | #659109 |
| 1.2.4 | Write Dockerfiles for class-service and the nginx frontend | 2 | Wed 02 Dec | 2 | Resolved | #659111 |
| 1.2.5 | Run all of FitOps locally with Docker Compose on Docker Desktop | 2 | Wed 02 Dec | 2.5 | Resolved | #659114 |

### 1.3 Plan written and tracked in Redmine

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 1.3.1 | Write the Business Requirements Document (BRD) | 3 | Thu 03 Dec | 1 | Resolved | #659594 |
| 1.3.2 | Write the decision records for the app, images and architecture | 3 | Thu 03 Dec | 1.5 | Resolved | #659596 |
| 1.3.3 | Draw the architecture diagram | 3 | Thu 03 Dec | 1 | Resolved | #659597 |
| 1.3.4 | Write the Technical Specification v1 | 3 | Thu 03 Dec | 2 | Resolved | #659598 |
| 1.3.5 | Write the Project Plan | 3 | Thu 03 Dec | 1 | Resolved | #659599 |
| 1.3.6 | Finalise the WBS and create the full Redmine plan | 3 | Thu 03 Dec | 1.5 | Resolved | #659600 |

### 1.4 Ready for Checkpoint 1 (#659848)

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 1.4.1 | Create the Databricks account, schema, volume and token | 4 | Fri 04 Dec | 1 | Resolved | #659849 |
| 1.4.2 | Test the data path once: export, upload to the volume, run a job | 4 | Fri 04 Dec | 2.5 | Resolved | #659850 |
| 1.4.3 | Set up my AWS access: new key, MFA, CLI profile, region | 4 | Fri 04 Dec | 1 | Resolved | #659851 |
| 1.4.4 | Set repository standards: CONTRIBUTING, PR template, .gitattributes | 4 | Fri 04 Dec | 0.5 | Resolved | #659852 |
| 1.4.5 | Prepare the Checkpoint 1 evidence page and demo | 4 | Fri 04 Dec | 1 | In Progress | #659853 |

## W2 · Put FitOps live in DEV and PROD from code

Goal: FitOps runs in DEV and PROD, both built and rebuilt from code (MH-1 to MH-3).

### 2.1 DEV VM built from code

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 2.1.1 | Write the Vagrantfile and provision.sh for automatic setup | 5 | Mon 07 Dec | 3 | New | – |
| 2.1.2 | Write setup-dev.sh to install everything inside a fresh VM by hand | 5 | Mon 07 Dec | 3 | New | – |
| 2.1.3 | Write install-k3s-flux.sh and bootstrap Flux in DEV | 5 | Mon 07 Dec | 2 | New | – |

### 2.2 FitOps described as Kubernetes code and running in DEV

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 2.2.1 | Write the Kustomize base for the five FitOps workloads and the ingress | 6 | Tue 08 Dec | 3.5 | New | – |
| 2.2.2 | Add PostgreSQL and Redis StatefulSets with init and persistence | 6 | Tue 08 Dec | 2.5 | New | – |
| 2.2.3 | Add the dev and prod overlays and verify FitOps in DEV | 6 | Tue 08 Dec | 2 | New | – |

### 2.3 AWS foundation built from code

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 2.3.1 | Write the Terraform bootstrap stack: state, ECR, buckets, SNS | 7 | Wed 09 Dec | 3 | New | – |
| 2.3.2 | Write the Terraform network: VPC, subnet, internet gateway, security group | 7 | Wed 09 Dec | 2.5 | New | – |
| 2.3.3 | Write the IAM roles with the permissions boundary | 7 | Wed 09 Dec | 2.5 | New | – |

### 2.4 FitOps live in PROD and rebuildable

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 2.4.1 | Create the EC2 instance with cloud-init running install-k3s-flux.sh | 8 | Thu 10 Dec | 3 | New | – |
| 2.4.2 | Load PROD secrets from Parameter Store with External Secrets | 8 | Thu 10 Dec | 1.5 | New | – |
| 2.4.3 | Push the images to ECR and deploy FitOps to PROD through Flux | 8 | Thu 10 Dec | 1.5 | New | – |
| 2.4.4 | Prove a full rebuild and check tags and names | 8 | Thu 10 Dec | 2 | New | – |

### 2.5 Checkpoint 2 passed; PROD on a schedule

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 2.5.1 | Prepare the Checkpoint 2 evidence page and demo | 9 | Fri 11 Dec | 1 | New | – |
| 2.5.2 | Automate the evening stop and morning start | 9 | Fri 11 Dec | 1.5 | New | – |
| 2.5.3 | Run the data generator in PROD on a schedule | 9 | Fri 11 Dec | 1.5 | New | – |
| 2.5.4 | Write the runbook sections and decision records for DEV and PROD | 9 | Fri 11 Dec | 2 | New | – |

## W3 · Release changes safely and see every service's health

Goal: A one-service change reaches PROD after approval and can be rolled back; health visible with alerts and a measured SLO (MH-4, MH-5).

### 3.1 Every change built, tested and scanned

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 3.1.1 | Install Jenkins in the DEV VM as code | 10 | Mon 14 Dec | 3 | New | – |
| 3.1.2 | Write the Jenkinsfile: changed service, tests, build, Trivy gate, push | 10 | Mon 14 Dec | 5 | New | – |

### 3.2 Approved changes reach PROD safely

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 3.2.1 | Deploy the new image to DEV from the pipeline and verify it | 11 | Tue 15 Dec | 2.5 | New | – |
| 3.2.2 | Promote the same digest to PROD after approval and verify it | 11 | Tue 15 Dec | 3 | New | – |
| 3.2.3 | Prove a zero-downtime rolling update, a rollback and autoscaling | 11 | Tue 15 Dec | 2.5 | New | – |

### 3.3 Every service's health visible with alerts

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 3.3.1 | Deploy Prometheus, Alertmanager and Grafana through Flux | 12 | Thu 17 Dec | 3 | New | – |
| 3.3.2 | Build the Grafana dashboards as code | 12 | Thu 17 Dec | 2 | New | – |
| 3.3.3 | Define the SLO and alert rules with email through SNS | 12 | Thu 17 Dec | 2 | New | – |
| 3.3.4 | Fire and resolve an alert and record the evidence | 12 | Thu 17 Dec | 1 | New | – |

### 3.4 Checkpoint 3 passed; PROD watched from outside and backed up

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 3.4.1 | Prepare the Checkpoint 3 evidence page and demo | 13 | Fri 18 Dec | 1 | New | – |
| 3.4.2 | Send host metrics and logs to CloudWatch with 7-day retention and alarms | 13 | Fri 18 Dec | 2.5 | New | – |
| 3.4.3 | Add the external availability probe | 13 | Fri 18 Dec | 2 | New | – |
| 3.4.4 | Back up PostgreSQL to S3 and snapshot the disk daily | 13 | Fri 18 Dec | 2 | New | – |
| 3.4.5 | Write the decision record for the CI tool | 13 | Fri 18 Dec | 0.5 | New | – |

## W4 · Protect the data, report the business, document and freeze

Goal: Backups, recovery drills, daily business report, security, cost and every document ready; final release frozen by Thu 24 Dec 17:00 (MH-6 to MH-10).

### 4.1 Daily business report working

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 4.1.1 | Write the export job to S3 raw and the Databricks volume | 14 | Mon 21 Dec | 3.5 | New | – |
| 4.1.2 | Write the Databricks bundle: bronze and silver with MERGE | 14 | Mon 21 Dec | 2.5 | New | – |
| 4.1.3 | Add the data checks and the gold tables | 14 | Mon 21 Dec | 2 | New | – |
| 4.1.4 | Build the dashboard and failure email; prove re-run, backfill and rebuild | 15 | Tue 22 Dec | 2.5 | New | – |

### 4.2 Data restore proven and failures rehearsed

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 4.2.1 | Prove a restore and the automatic restore after rebuild | 15 | Tue 22 Dec | 2.5 | New | – |
| 4.2.2 | Run the failure drills and write the Recovery Plan and Test Report | 15 | Tue 22 Dec | 3 | New | – |

### 4.3 Secured, costed and documented

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 4.3.1 | Add network policies, pod security and metadata restrictions | 16 | Wed 23 Dec | 2 | New | – |
| 4.3.2 | Run the security review: secrets, Trivy config, IAM and security group | 16 | Wed 23 Dec | 1.5 | New | – |
| 4.3.3 | Write the Cost Report | 16 | Wed 23 Dec | 1.5 | New | – |
| 4.3.4 | Write the Operations Runbook, the final Technical Specification and all decision records | 16 | Wed 23 Dec | 3 | New | – |

### 4.4 Checkpoint 4 passed and final release frozen

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 4.4.1 | Check every document against what runs and fix the gaps | 17 | Thu 24 Dec | 1.5 | New | – |
| 4.4.2 | Write the release declaration | 17 | Thu 24 Dec | 1.5 | New | – |
| 4.4.3 | Make the presentation slides (8 at most) | 17 | Thu 24 Dec | 1.5 | New | – |
| 4.4.4 | Tag v1.0-final and publish the Checkpoint 4 evidence page by 17:00 | 17 | Thu 24 Dec | 1 | New | – |
| 4.4.5 | Stop PROD and switch off the start schedule before the holiday | 17 | Thu 24 Dec | 0.5 | New | – |

## W5 · Present and hand over

Goal: Platform running for my 20-minute presentation; everything on AWS destroyed with proof; reflection written.

### 5.1 Platform ready for the presentation

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 5.1.1 | Bring PROD back after the holiday and check it end to end | 18 | Mon 28 Dec | 1.5 | New | – |
| 5.1.2 | Rehearse the 20-minute presentation and the live tasks | 18 | Mon 28 Dec | 2 | New | – |

### 5.2 Platform presented and handed over

| ID | Task | Day | Date | Est h | Status | Redmine |
|---|---|---|---|---|---|---|
| 5.2.1 | Give the presentation and start destroying AWS live | 19 | Tue 29 Dec | 1 | New | – |
| 5.2.2 | Finish destroying everything on AWS and post the clean-up proof | 19 | Tue 29 Dec | 1 | New | – |
| 5.2.3 | Write my reflection and close all tickets | 19 | Tue 29 Dec | 1 | New | – |
