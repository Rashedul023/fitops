# FitOps · Architecture

```mermaid
flowchart TB
  members(["Gym members · browser"])
  gh[("GitHub · private repo<br/>app · deploy · infra · databricks")]

  subgraph laptop["My laptop · Windows · 16 GB"]
    direction TB
    compose["Local run · Docker Compose · localhost:8080"]
    subgraph devvm["DEV VM · Vagrant + shell script · 4 vCPU / 8 GB · 192.168.56.10"]
      direction LR
      jenkins["Jenkins<br/>test → build → Trivy → push"]
      subgraph k3sdev["k3s · DEV · same manifests, 1 replica"]
        fluxd["Flux"]
        appd["Traefik → FitOps<br/>PostgreSQL · Redis"]
        mond["Monitoring (small)"]
      end
    end
  end

  subgraph aws["AWS ap-south-1 · built by Terraform · tagged trainee-&lt;id&gt;"]
    direction TB
    subgraph boot["bootstrap stack · lives all month"]
      direction LR
      tfstate[("S3 · Terraform state<br/>native locking")]
      ecr[("ECR · images")]
      s3b[("S3 · backups")]
      s3r[("S3 · raw data")]
      sns["SNS · alert email"]
    end
    subgraph prodstack["prod stack · destroy and rebuild freely"]
      direction TB
      subgraph ops["Around the server"]
        direction LR
        ssm[("Parameter Store · secrets")]
        sched["Scheduler<br/>start 09:00 · stop 18:30"]
        probe["Lambda probe · 5 min"]
        cw["CloudWatch · logs 7 d · alarms"]
        dlm["DLM · daily snapshot"]
      end
      subgraph vpc["VPC · public subnet · internet gateway · no NAT · no Elastic IP"]
        subgraph ec2["EC2 t3a.medium · SG TCP 80 only · admin via SSM · cloud-init installs k3s + Flux"]
          direction TB
          slb["k3s ServiceLB :80 → Traefik ingress"]
          fe["frontend · nginx · routes /api/*"]
          subgraph svcs["fitops-prod"]
            direction LR
            member["member-service<br/>FastAPI · 2 pods"]
            membership["membership-service<br/>FastAPI · 2 pods"]
            cls["class-service<br/>Node · HPA 2–3"]
            notif["notification-service<br/>FastAPI · 2 pods"]
          end
          subgraph data["data on EBS gp3 30 GB"]
            direction LR
            pg[("PostgreSQL 17<br/>members · billing · classes")]
            redis[("Redis 8<br/>cache + fitops-events")]
          end
          subgraph platform["platform"]
            direction LR
            fluxp["Flux"]
            eso["External Secrets"]
            jobs["CronJobs<br/>generator · export · backup<br/>restore-if-empty"]
            mon["Prometheus · Alertmanager · Grafana"]
            cwa["CloudWatch agent"]
          end
        end
      end
    end
  end

  subgraph dbx["Databricks Free Edition"]
    direction LR
    vol["Volume"] --> bronze["Bronze"] --> silver["Silver · MERGE"] --> checks{"Checks"}
    checks -->|pass| gold["Gold"] --> dash["Dashboard"]
    checks -->|fail| mail["Email"]
  end

  members -->|"HTTP :80"| slb --> fe
  fe --> member & membership & cls & notif
  cls -->|"/internal"| membership
  member & membership & cls --> pg
  membership & cls -->|events| redis -->|consumer group| notif

  jenkins -->|push image| ecr
  jenkins -.->|commit digest| gh
  fluxd -.->|pull| gh
  fluxp -.->|pull| gh
  ec2 -->|pull image| ecr

  eso -->|read| ssm
  jobs --> s3b & s3r
  jobs -->|upload + run| vol
  mon -->|alerts| sns
  cwa --> cw -->|alarms| sns
  probe -->|HTTP check| slb
  sched -->|stop / start| ec2
  dlm -->|snapshot| data
```
