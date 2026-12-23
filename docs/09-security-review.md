# 09 Security Review

Date: 23 Dec 2026 · Ticket: #660693 · Reviewer: Md. Rashedul Islam (trainee 30251)

Goal: check the platform end to end (code, images, cluster, cloud) and decide each finding: **fixed now**, **accepted** with a reason, or **later**.

## 1. What was checked

| Layer | Control | How it was checked | Result |
|---|---|---|---|
| Git: files | no secrets in committed files | Trivy secret scan of `git archive HEAD` (ignored files such as `.env`, `dev/.secrets/` are not in Git and not scanned) | 0 secrets |
| Git: history | no secret ever committed | Trivy secret scan of `git log -p --all` (29,571 lines) | 0 secrets |
| Images | secrets and vulnerabilities blocked before push | Jenkins pipeline secret scan and image scan gate (existing) | in place |
| Terraform, Dockerfiles | safe cloud and image settings | `trivy config` on the committed tree | 37 findings: 1 critical, 5 high (section 3) |
| Kubernetes (PROD) | safe pod settings | `trivy config` on `kubectl kustomize deploy/overlays/prod` (48 objects, as Flux applies them) | 46 findings: 2 high, 4 medium, 40 low |
| Network inside the cluster | only needed paths open | NetworkPolicies, default deny (#660692, DR-33); `scripts/netpol-check.sh` | 14/14 expected on DEV and PROD |
| Pods | no privileged or root pods | Pod Security `restricted` enforced on `fitops-prod` | non-compliant pod refused |
| Instance metadata | stolen-token risk | IMDSv2 required, hop limit 2; metadata reachable only from the 4 AWS-user pods | no token 401, token 200 |
| IAM | least privilege | all 9 `trainee-30251-fitops-role-*` policies read with the AWS CLI | 1 leftover, fixed (F1) |
| Security group | only the website open | `trainee-30251-fitops-sg-app` read with the AWS CLI | in: TCP 80 only; out: all (F3) |

## 2. Fixed now

| ID | Finding | Fix | Proof |
|---|---|---|---|
| F1 | The node role still had read/write on the raw-data bucket. It was needed before the export got its own role (role-exporter); the export now uses role-exporter only. | Removed statements `OwnDataBuckets` and `OwnDataObjects` from `infra/terraform/prod/iam.tf`. Plan: `aws_iam_role_policy.node` updated in place, 0 added, 0 destroyed. | Manual export after the change: 93 rows exported, Databricks run started. |
| F2 | `.build/` (local build output) was not in `.gitignore`, so it could be committed by mistake. | Added `.build/` to `.gitignore`. | `git check-ignore .build/` prints the path. |

The controls added in #660692 (network policies, Pod Security, IMDSv2) close the in-cluster part of this review.

## 3. Findings: decisions

Scanner IDs are Trivy check IDs. "Count" is the number of places it was found.

| ID | Finding | Severity | Count | Where | Decision | Reason |
|---|---|---|---|---|---|---|
| F3 | Security group allows all outbound traffic (AWS-0104) | Critical | 1 | `prod/network.tf` | Accepted, reduced; **later** | Pods are already limited by the network policies (only the 4 AWS-user pods get HTTPS out). The node needs ECR, S3, SSM, GitHub (Flux), Databricks; their addresses change, and a security group cannot filter by name. Later: allow only TCP 443, 22 (Flux over SSH) and 80. |
| F4 | Subnet gives a public IP (AWS-0164) | High | 1 | `prod/network.tf` | Accepted | Cost choice: no NAT gateway. Inbound is only TCP 80; no SSH key or port; admin access through SSM only. |
| F5 | S3 buckets not encrypted with a customer KMS key (AWS-0132) | High | 3 | `bootstrap/main.tf` | Accepted | Buckets are encrypted at rest by AWS (SSE-S3). A customer key adds cost and key management; the data is synthetic. |
| F6 | SNS topic not encrypted (AWS-0095) | High | 1 | `bootstrap/sns.tf` | Accepted | Carries only alert text. The free AWS-managed key would stop CloudWatch alarms from publishing; a customer key costs about $1/month. |
| F7 | postgres and redis root filesystem writable (KSV-0014) | High | 2 | PROD manifests | **Later** | Both still run as non-root, without capabilities, with seccomp (Pod Security restricted). Read-only root needs extra temporary volumes; changing the data pods is not worth the risk this close to handover. All other containers already use a read-only root (the scan flags only these two). |
| F8 | Image from an untrusted registry (KSV-0125) | Medium | 5 | backup, restore test, postgres init, both exporters | Accepted; **later** | Official images (aws-cli, postgres and redis exporters) with fixed tags. Later: copy to own ECR and pin by digest. |
| F9 | ConfigMap holds sensitive data: `LOG_LEVEL` (KSV-01010) | Medium | 1 | `fitops-config` | False positive | `LOG_LEVEL` is not secret. Real secrets are Kubernetes Secrets filled from Parameter Store. |
| F10 | No VPC Flow Logs (AWS-0178) | Medium | 1 | `prod/network.tf` | Accepted | One instance; traffic already limited by the security group and network policies; logs cost money. |
| F11 | No CPU limit (KSV-0011) | Low | 17 | PROD manifests | Accepted, on purpose | CPU limits on 2 vCPUs cause throttling. CPU requests and memory limits are set. |
| F12 | User or group ID below 10000 (KSV-0020, KSV-0021) | Low | 25 | PROD manifests | Accepted | All containers run as non-root (enforced by Pod Security) with the IDs their images use. |
| F13 | ECR repositories not KMS-encrypted (AWS-0033) | Low | 8 | `bootstrap/ecr.tf` | Accepted | Encrypted by AWS (AES-256). |
| F14 | No `HEALTHCHECK` in Dockerfiles (DS-0026) | Low | 7 | Dockerfiles | Not applicable | Kubernetes ignores it; readiness and liveness probes do this job. |
| F15 | Log groups without a customer key (AWS-0017) | Low | 5 | `prod/observability.tf`, `backup.tf`, `probe.tf` | Accepted | CloudWatch encrypts logs by default. |
| F16 | S3 access logging off (AWS-0089) | Low | 3 | `bootstrap/main.tf` | Accepted | Cost; access only through the scoped roles. |
| F17 | Lambda without X-Ray tracing (AWS-0066) | Low | 2 | `backup.tf`, `probe.tf` | Accepted | Small functions; their logs are in CloudWatch. |
| F18 | Policy attached directly to a user (AWS-0143) | Low | 1 | `bootstrap/ci.tf` | Accepted; **later** | The Jenkins CI identity; its permissions are limited to pushing to the 8 own ECR repos. Later: keyless OIDC instead of an access key. |

Found by review, not by a scanner:

| ID | Finding | Decision | Reason |
|---|---|---|---|
| F19 | The website is HTTP only, no TLS | Accepted; **later** | No domain name for a certificate; the data is synthetic (demo). Later: domain, certificate, HTTPS only. |
| F20 | Snapshot role can create and delete snapshots, but its Lambda is disabled | **Later** | Limited to resources tagged `Owner=trainee-30251`; nothing calls it. Remove it together with the snapshot Lambda. |
| F21 | Prometheus alerts are off on PROD (Test Report F6) | **Later** | Detection gap, not an access risk. CloudWatch alarms (disk, memory, 2 status checks) and the outside probe still alert by SNS. |
| F22 | `"*"` resources in IAM | Accepted | Only for actions AWS does not allow to narrow: `ecr:GetAuthorizationToken`, `Describe*`, `cloudwatch:PutMetricData`. |

## 4. Later list

| Item | From |
|---|---|
| Security group outbound: only TCP 443, 22, 80 | F3 |
| Read-only root filesystem for postgres and redis | F7 |
| Third-party images copied to ECR, pinned by digest | F8 |
| CI without an access key (OIDC) | F18 |
| Domain and HTTPS | F19 |
| Remove the snapshot role and Lambda | F20 |
| Prometheus alerts back on PROD | F21 |

## 5. Evidence

| File | Content |
|---|---|
| `docs/security/secret-scan.txt` | Trivy secret scan: committed files and full history |
| `docs/security/config-scan-terraform-docker.txt` | `trivy config`: Terraform and Dockerfiles |
| `docs/security/config-scan-k8s-prod.txt` | `trivy config`: PROD manifests as rendered |
| `docs/security/iam-and-sg.txt` | All role policies and the security group (account ID masked) |

Screenshots in Redmine #660693: RM-660693-01 to 04.

## 6. How to repeat

On the DEV VM in `/vagrant` (Trivy 0.77.0):

```bash
rm -rf /tmp/fitops-scan /tmp/history /tmp/render && mkdir -p /tmp/fitops-scan /tmp/history /tmp/render
git -c safe.directory=/vagrant archive HEAD | tar -x -C /tmp/fitops-scan
git -c safe.directory=/vagrant log -p --all > /tmp/history/git-history.patch
trivy fs --scanners secret --exit-code 1 /tmp/fitops-scan
trivy fs --scanners secret --exit-code 1 /tmp/history
(cd /tmp/fitops-scan && kubectl kustomize deploy/overlays/prod > /tmp/render/fitops-prod.yaml)
trivy config -q --skip-dirs deploy /tmp/fitops-scan
trivy config -q /tmp/render
```

Note: `trivy config` does not accept `--no-progress` (it stops with "unknown flag").

On the laptop (`AWS_PROFILE=fitops`), read-only: `aws iam list-roles`, `aws iam get-role-policy` for each `trainee-30251-fitops-role-*`, and `aws ec2 describe-security-groups --filters Name=group-name,Values=trainee-30251*`. Mask the account ID before saving.

Before committing any output: `grep -nE 'AKIA|ASIA|SecretAccessKey|password' docs/security/*.txt` must show no value (masked `****` lines and comments are fine).
