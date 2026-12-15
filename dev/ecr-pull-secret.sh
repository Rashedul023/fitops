#!/usr/bin/env bash
# DEV VM: keeps the Secret "ecr-pull" in fitops-dev fresh, so DEV pulls the SAME images from ECR
# as PROD (DR-25). Installed by setup-dev.sh as /usr/local/bin/fitops-dev-ecr-secret and run by the
# systemd timer fitops-dev-ecr-secret (2 min after boot, then every 6 h; an ECR token lasts 12 h).
# Uses the CI user's key (/etc/fitops/ci-aws.env, root only) to assume role-ci, which may pull.
set -euo pipefail
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml AWS_REGION=ap-south-1
# shellcheck source=/dev/null
set -a; source /etc/fitops/ci-aws.env; set +a
export AWS_ACCESS_KEY_ID="$AWS_CI_ACCESS_KEY_ID" AWS_SECRET_ACCESS_KEY="$AWS_CI_SECRET_ACCESS_KEY"
unset AWS_SESSION_TOKEN AWS_PROFILE

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
read -r AK SK ST < <(aws sts assume-role \
  --role-arn "arn:aws:iam::${ACCOUNT}:role/trainee-30251-fitops-role-ci" \
  --role-session-name dev-ecr-pull --duration-seconds 3600 \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
[ -n "${ST:-}" ] || { echo "could not assume role-ci"; exit 1; }
export AWS_ACCESS_KEY_ID="$AK" AWS_SECRET_ACCESS_KEY="$SK" AWS_SESSION_TOKEN="$ST"

TOKEN=$(aws ecr get-login-password)
kubectl get namespace fitops-dev >/dev/null 2>&1 || kubectl create namespace fitops-dev >/dev/null
kubectl -n fitops-dev create secret docker-registry ecr-pull \
  --docker-server="${ACCOUNT}.dkr.ecr.ap-south-1.amazonaws.com" \
  --docker-username=AWS --docker-password="$TOKEN" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null
echo "$(date '+%F %T') ecr-pull refreshed in fitops-dev"
