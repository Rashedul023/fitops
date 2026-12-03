# DR-1 · Application: FitOps, own code, four services

**Status:** Accepted · Tue 1 Dec 2026

**Problem.** The client's product must be chosen on Day 1 and is then locked. It needs at least four services plus a customer screen, its own data per service, two kinds of storage, direct service-to-service calls, a background job and more than one language (Handbook 3.1). Features earn no marks.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Own app, category 17 Gym / Fitness** (chosen) | My stack, so I understand every part; sized for 4 GB; no old DevOps files to delete | Written on Day 1–2; no real users (a generator fills this) |
| Open-source microservices app | Ready-made, often larger | Unfamiliar stacks; often too heavy for 4 GB; its Docker/K8s/pipeline files must be deleted |
| Open-source + own services | Less to write | Two code styles; open-source rules still apply |

| Service split | Pros | Cons |
| --- | --- | --- |
| **4 services** (chosen) | Meets every rule; one owner per database; booking safe in one transaction; 8 pods at 2 replicas | class-service is the busiest |
| 3 services | Smallest | Fails the "at least four services" rule |
| 6 services (booking, payment, check-in split) | More "microservice-like" | 12 pods, more memory and calls; extra features earn no marks |

**Decision.** FitOps, my own code, with four services and a web screen:

| Service | Language | Job | Data |
| --- | --- | --- | --- |
| member-service | Python / FastAPI | Sign up, log in, JWT | PostgreSQL `members_db` |
| membership-service | Python / FastAPI | Plans, subscriptions, demo payments | PostgreSQL `billing_db` |
| class-service | Node.js / Express | Timetable, bookings, check-in | PostgreSQL `classes_db`, Redis cache |
| notification-service | Python / FastAPI | Background worker for events | Redis |
| frontend | React + nginx | Member screen | – |

**Why.** I know this stack, so I understand every service and can spend my time on the platform. The gym domain is familiar, has a real concurrency problem (class capacity), a natural background job (confirmations) and a natural daily report (revenue, bookings, attendance). Bookings stay in class-service so a place is checked and reserved in one transaction.

**Consequences.** class-service is the busiest service. One PostgreSQL server holds three separate databases to save memory (A-04). Redis holds both cache and events; losing it loses only in-flight notifications.
