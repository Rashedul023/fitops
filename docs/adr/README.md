# Decision records

One file per decision: problem, options, decision, why, consequences. New records are added as the project goes; a changed decision gets a new record that replaces the old one.

| # | Decision | Status |
| --- | --- | --- |
| [DR-1](0001-application-and-services.md) | Application: FitOps, own code, four services | Accepted |
| [DR-2](0002-container-images.md) | Container images: small bases, non-root, no HIGH/CRITICAL findings | Accepted |
| [DR-3](0003-config-and-secrets.md) | Configuration from the environment; no start without JWT_SECRET | Accepted |
| [DR-4](0004-frontend-nginx-routing.md) | Frontend: unprivileged nginx routes /api, addresses set at start | Accepted |
| [DR-5](0005-local-docker-compose.md) | Local run with Docker Compose | Accepted |
| [DR-6](0006-kubernetes-k3s.md) | k3s for DEV and PROD | Accepted |
| [DR-7](0007-dev-environment.md) | DEV: Vagrant VM with an automatic and a manual install script | Accepted |
| [DR-8](0008-delivery-jenkins-flux.md) | Jenkins for CI, Flux for GitOps | Accepted |
| [DR-9](0009-manifests-kustomize.md) | Kustomize for FitOps; Helm only for add-ons | Accepted |
| [DR-10](0010-traffic-entry-ingress.md) | Traefik ingress on port 80, no AWS load balancer | Accepted |
| [DR-11](0011-replicas-and-capacity.md) | Replicas, autoscaling and the 4 GB memory budget | Accepted |
| [DR-12](0012-messaging-redis-streams.md) | Messaging with Redis Streams | Accepted |
| [DR-13](0013-monitoring-placement.md) | Monitoring inside PROD, plus CloudWatch and a probe | Accepted |
| [DR-14](0014-terraform-state.md) | Terraform: two stacks, S3 state with native locking | Accepted |
| [DR-15](0015-network-public-ip.md) | Network without NAT gateway or Elastic IP | Accepted |
| [DR-16](0016-dev-images.md) | DEV images built inside the VM until Jenkins (Week 3) | Accepted |
