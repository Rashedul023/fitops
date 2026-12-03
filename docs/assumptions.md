# Assumptions

Day 1 · 1 Dec 2026 · Md. Rashedul Islam

| # | Assumption | Why | Affects |
| --- | --- | --- | --- |
| A-01 | The project runs 20 working days, Day 1 = Tue 1 Dec 2026, with checkpoints on Fri 4, Fri 11, Fri 18 and Thu 24 Dec, and no work on 16 and 25 Dec | Deliverables and Timeline, section 1 | WBS dates |
| A-02 | Feature freeze is Mon 28 Dec, final freeze Tue 29 Dec, final presentation and handover Wed 30 Dec | Deliverables and Timeline, section 1 | W5 plan |
| A-03 | FitOps is my own code, written with AI help, so no open-source licence applies | Handbook section 3: own code is allowed | README, Redmine AI hours |
| A-04 | One PostgreSQL server with a separate database and user per service counts as "each part keeps its own data" | Saves memory on the 4 GB instance; services still cannot read each other's data | Architecture, DR |
| A-05 | The SLO is measured during working hours only, because PROD is stopped every evening | AWS Guideline section 5 requires the daily stop | SLO, alerts |
| A-06 | Plain HTTP on port 80 is acceptable for PROD | No domains or certificates may be bought (Handbook section 1.3) | Security group, demo |
| A-07 | Payments and member emails are simulated; notifications are logged and stored, not sent | No third-party services allowed | MH-8 data, demo |

## Naming conventions

| Item | Convention | Example |
| --- | --- | --- |
| Branch | `feature/RM-<task #>-<short-name>` for new work, `fix/…` for a Bug, `hotfix/…` for a PROD Incident; one branch per Redmine **Task**, never per Story or Epic | `feature/RM-12345-require-jwt-secret` |
| Commit message | `refs #<task #> <what changed>` | `refs #12345 Require JWT_SECRET in every service` |
| Pull request | Branch into `main`, title `RM-<task #> <task subject>`, merged with a merge commit (no squash), branch deleted after merge | `RM-12345 Require JWT_SECRET from the environment` |
| Release tag | `v1.0.<n>`; final freeze `v1.0-final` | `v1.0.3` |
| Image tag | Short commit SHA | `3f9c2ab` |
| AWS resource name | `trainee-<id>-fitops-<type>-<role>[-<nn>]` | `trainee-<id>-fitops-ec2-app-01` |
| AWS tags | `Name`, `Owner = trainee-<id>`, `Project = fitops`, `Environment = prod`, `CostCenter = bjit-academy-ysd6-devops-cloud-final-project` | set once in Terraform |
| ECR repository | `trainee-<id>-fitops-ecr-<service>` | `trainee-<id>-fitops-ecr-class-service` |
| Parameter Store, log group | `/trainee-<id>/fitops/<name>` | `/trainee-<id>/fitops/databricks-token` |
| Kubernetes namespace | `fitops-dev`, `fitops-prod`, `monitoring` | – |
| Kubernetes labels | `app`, `env`, `owner` | `env=prod` |

The only commit made straight to `main` is the first one, because the repository is empty; every later change goes through a branch and a pull request.
