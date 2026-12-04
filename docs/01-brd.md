# FitOps — Business Requirements Document (BRD)

| | |
| --- | --- |
| Version | 1.0 · for Checkpoint 1 (Fri 4 Dec 2026) |
| Author | Md. Rashedul Islam, DevOps engineer (contractor) |
| Client | FitOps gym and fitness studio, represented by the engineering lead |
| Status | Draft for approval |

FitOps already works on a developer's laptop. This document states what the business needs from the platform that will put it in front of real members, and how the client will know each need is met. How it is built is in the [Technical Specification](04-technical-specification.md); when it is built is in the [Project Plan](03-project-plan.md).

## 1. Background and problem

FitOps lets gym members sign up, buy a membership plan, book fitness classes, check in, and receive confirmations. The product works, but only on one laptop.

| Today the client has | What it costs the business |
| --- | --- |
| No servers and no environments | No member outside the office can use the product |
| Manual builds and deployments | Every release is slow, risky and depends on one person |
| No monitoring or alerts | Members find the problems first |
| No backups and no recovery plan | One bad day could lose every member, payment and booking |
| No business reporting | The owner cannot see revenue, bookings or attendance without asking a developer |
| No documentation | Nobody else can run or fix the system |

## 2. Business objectives

| # | Objective | Measured by | Target |
| --- | --- | --- | --- |
| O-1 | Members can use FitOps online | The live system answers members' requests | 99% of requests succeed during service hours |
| O-2 | The product is fast enough to use | Time to answer a request | 95% of requests answered in under 0.5 s |
| O-3 | Releases are safe and routine | A change reaches the live system after one approval, and can be undone | No downtime during a release or a rollback |
| O-4 | Problems are seen first by the business | Alerts reach the client by email | An alert within 5 minutes of a service going down |
| O-5 | Data is never lost for good | Proven restore from backup | At most one working day of data at risk; restore proven |
| O-6 | The owner sees the business every day | Daily report | Updated automatically every working day |
| O-7 | Running cost is known and low | Cost report | Monthly cost stated; kept within the assigned AWS budget |
| O-8 | The client does not depend on one person | Documents | Another engineer can run and rebuild the platform from them |

## 3. Scope

**In scope**

- A live environment (PROD) on AWS and a test environment (DEV) on the contractor's computer.
- Everything built and changed from code, including the infrastructure.
- Every service running in containers on Kubernetes.
- An automatic, tested and security-checked release path with one approval step and rollback.
- Health dashboards, an agreed service level and email alerts.
- Daily backups, a proven restore and rehearsed failures.
- A daily business report built automatically from the application's data.
- Security controls, a cost report and handover documents.

**Out of scope**

- New application features. They carry no value for this engagement.
- Real card payments and real emails to members. Payments are simulated; member notifications are stored and shown in the app.
- A custom domain name and HTTPS certificate, because nothing may be bought outside the AWS budget.
- High availability across several servers or zones. It is designed and costed only.
- Running the platform after handover. Everything on AWS is destroyed on Wed 30 Dec.

## 4. Stakeholders

| Stakeholder | Interest | Involvement |
| --- | --- | --- |
| Gym owner (the client), represented by the engineering lead | A working, safe, affordable platform and a daily report | Weekly checkpoints, acceptance at handover |
| Gym members | A product that works and is fast | Use the web app |
| Contractor (Md. Rashedul Islam) | Deliver and defend the platform | Plans, builds, operates, documents, presents |
| A future operator | Run and fix the platform without the contractor | Reads the runbook and decision records |

## 5. Business requirements

Each requirement maps to one of the client's ten must-haves (MH). All are mandatory.

| ID | Requirement | Acceptance criteria (how the client checks it) | MH | Checkpoint |
| --- | --- | --- | --- | --- |
| BR-01 | Members can use a live system; every change is tried on a test copy first | The app works on the live address and on the test copy | 1 | 2 · Fri 11 Dec |
| BR-02 | Nothing is built by hand; any environment can be rebuilt from code by someone else | The live environment is destroyed and rebuilt from code, and the app works again with its data, with no manual step | 2 | 2 · Fri 11 Dec |
| BR-03 | Every service runs in containers on Kubernetes, in both environments | Every service is shown running and healthy in both | 3 | 2 · Fri 11 Dec |
| BR-04 | A change to one service goes live automatically after the client's approval: tested, security-checked, and the same build that was tested; a bad release can be undone without downtime | A one-line change travels to the live system; the live system runs the tested build; a bad release is rolled back while the app keeps working | 4 | 3 · Fri 18 Dec |
| BR-05 | The business sees the health of every service, is alerted when something breaks, and has an agreed service level that is measured | A dashboard shows every service; an alert email arrives when a service is stopped and clears when it returns; the service level is shown | 5 | 3 · Fri 18 Dec |
| BR-06 | Data is backed up and can be restored; failures are rehearsed; recovery time and possible data loss are stated | A backup is restored and checked; failures are caused on purpose and recover; measured recovery times are reported | 6 | 4 · Thu 24 Dec |
| BR-07 | The platform is secure: no secrets in code or images, each part has only the access it needs, nothing is public that need not be | Only the web address is reachable from the internet; scans show no secrets and no serious known vulnerabilities | 7 | 4 · Thu 24 Dec |
| BR-08 | Every working day, the application's data is collected automatically, cleaned and turned into a business report; the client is told when a run fails or the data looks wrong; a day can be re-run without duplicates; raw data is kept so any report can be rebuilt | Several days of automatic runs; the report opens with today's numbers; a failed run sends an email; a re-run changes nothing; the report is rebuilt from raw data and matches | 8 | 4 · Thu 24 Dec |
| BR-09 | The running cost is known now and per month, and kept low | A cost report with spend to date and a monthly estimate | 9 | 4 · Thu 24 Dec |
| BR-10 | Another engineer can operate, fix and rebuild the platform from the documents | A procedure is followed from the runbook alone | 10 | 4 · Thu 24 Dec |

## 6. What the product does (for the business)

The product itself is not changed during the engagement. These are the business functions the platform must keep working, and that the demos use.

| ID | Business function |
| --- | --- |
| BF-01 | A visitor creates an account and logs in |
| BF-02 | A member buys a Monthly, Quarterly or Yearly plan (demo payment) |
| BF-03 | A member sees the next 7 days of classes with spots left |
| BF-04 | A member with an active plan books a class; a class is never overbooked |
| BF-05 | A member cancels an upcoming booking or checks in on the day of the class |
| BF-06 | A member receives a confirmation for every payment, booking, cancellation and check-in |

## 7. The daily business report

The report answers the owner's questions about each working day. It never shows a member's name, email or phone number.

| Question | Measure |
| --- | --- |
| How much did we earn? | Revenue in BDT, total and by plan |
| Are we growing? | New members; active memberships |
| Are classes being used? | Bookings, cancellations and check-ins per day |
| Do members turn up? | Attendance rate: check-ins out of bookings for classes that took place |
| Which classes are full or empty? | Fill rate per class and time slot |

## 8. Service level and recovery (business view)

| Item | Commitment |
| --- | --- |
| Service hours | Working days, 09:30–18:00 Dhaka time. The live system is switched off outside these hours to save cost. |
| Availability | 99% of requests succeed during service hours, measured over 7 days |
| Speed | 95% of requests answered in under 0.5 s |
| A service crashes | Back by itself within 1 minute |
| The server restarts | Back by itself within 10 minutes |
| The whole live environment is lost | Rebuilt from code and backup within 60 minutes |
| Data at risk in the worst case | The activity since the last daily backup (at most one working day) |

These are targets. The measured values replace them in the Recovery Test Report and the release declaration.

## 9. Constraints and assumptions

**Constraints**

- One AWS account and region assigned by the client; one small server (`t3a.medium`, 2 vCPU, 4 GB memory, up to 30 GB disk); no load balancer, NAT gateway or fixed public address.
- Every AWS resource is created from code, tagged to its owner and named `trainee-<id>-fitops-…`.
- Nothing is paid for outside the AWS budget: no third-party services, domains or certificates.
- The business report uses Databricks Free Edition, which has a daily usage limit.
- Twenty working days from Tue 1 Dec to Wed 30 Dec 2026; no work on 16 and 25 Dec.

**Assumptions**

- Because the live server has no fixed public address, its address changes each morning. The current address is published automatically after every start.
- Test data comes from a data generator; no real member data is used.
- Demo payments and stored notifications are enough to prove the business flows.

## 10. Acceptance

The client accepts the platform at the final presentation on Wed 30 Dec 2026 when:

1. The application runs in DEV and PROD, built and deployed only through code and pipelines.
2. A change to one service reaches PROD on its own, tested and security-checked, with no manual step except approval.
3. The health of every service is visible, an alert is sent when something breaks, and it can be recovered.
4. Every requirement in section 5 is shown working, and another engineer could run the platform from the documents.
5. The contractor explains and defends every decision live.

## 11. Glossary

| Term | Meaning |
| --- | --- |
| PROD | The live environment members use, on AWS |
| DEV | The test copy on the contractor's computer |
| MH | One of the client's ten must-haves |
| Service level | A measured target for availability and speed |
| Rollback | Returning the live system to the previous working version |
| Backup / restore | A saved copy of the data / bringing that copy back |
