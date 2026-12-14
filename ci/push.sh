#!/usr/bin/env bash
# main only: pushes the scanned images to ECR, tag = git SHA (DR-23).
# Starts with the CI user's key (from Jenkins, masked), assumes role-ci, and pushes with
# the role's 1-hour credentials. Docker's ECR login goes to a temporary folder that is
# deleted at the end, so no login stays on the VM. Never prints a credential.
#   bash ci/push.sh member-service frontend ...
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh
: "${AWS_ACCESS_KEY_ID:?missing (Jenkins credential aws-ci-user)}"
: "${AWS_SECRET_ACCESS_KEY:?missing (Jenkins credential aws-ci-user)}"
: "${CI_ROLE_NAME:=trainee-30251-fitops-role-ci}"
REGION="${AWS_REGION:-ap-south-1}"
unset AWS_SESSION_TOKEN AWS_PROFILE

# 1. CI user -> role-ci
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
ROLE_ARN="arn:aws:iam::${ACCOUNT}:role/${CI_ROLE_NAME}"
read -r AK SK ST < <(aws sts assume-role --role-arn "$ROLE_ARN" \
  --role-session-name "jenkins-${BUILD_NUMBER:-manual}" --duration-seconds 3600 \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
[ -n "${ST:-}" ] || { echo "could not assume $ROLE_ARN (see the error above)"; exit 1; }
export AWS_ACCESS_KEY_ID="$AK" AWS_SECRET_ACCESS_KEY="$SK" AWS_SESSION_TOKEN="$ST"
unset AK SK ST
echo "acting as: $(aws sts get-caller-identity --query Arn --output text)"

# 2. Docker login to ECR, kept in a temporary folder
REGISTRY="${ACCOUNT}.dkr.ecr.${REGION}.amazonaws.com"
DOCKER_CONFIG=$(mktemp -d); export DOCKER_CONFIG
trap 'rm -rf "$DOCKER_CONFIG"' EXIT
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
echo "logged in to $REGISTRY"

# 3. Push each scanned image (repositories are immutable: an existing tag is never pushed again)
for img in "$@"; do
  repo="trainee-30251-fitops-ecr-$img"
  target="$REGISTRY/$repo:$TAG"
  if aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$TAG" >/dev/null 2>&1; then
    echo "== $img: $TAG already in ECR, not pushed again"
  else
    echo "== push $img -> $repo:$TAG"
    docker tag "$LOCAL_REPO/$img:$TAG" "$target"
    docker push --quiet "$target"
  fi
  digest=$(aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$TAG" \
           --query 'imageDetails[0].imageDigest' --output text)
  echo "$img $TAG $digest" | tee -a reports/digests.txt
done
echo "Pushed. Digests in reports/digests.txt (pinned in DEV and PROD by the next task)."
