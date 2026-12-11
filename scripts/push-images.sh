#!/usr/bin/env bash
# Builds FitOps images with Docker Desktop, pushes them to my ECR repos and pins
# the PROD overlay to their digests (Day 8 #660652; generator added Day 9 #660657).
# All six images by default, or only the ones named:  bash scripts/push-images.sh generator
# Tag = git short commit, because the ECR repos are IMMUTABLE (a tag can never be reused).
# Run from the repo root in Git Bash:  export AWS_PROFILE=fitops;  bash scripts/push-images.sh
set -euo pipefail

REGION=ap-south-1
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"
OVERLAY=deploy/overlays/prod/kustomization.yaml
TAG=$(git rev-parse --short HEAD)
SERVICES="${*:-member-service membership-service class-service notification-service frontend generator}"

[ -z "$(git status --porcelain -- services frontend tools 2>/dev/null)" ] || \
  echo "WARNING: uncommitted changes in services/, frontend/ or tools/ - the tag $TAG will not match them"

aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"

for svc in $SERVICES; do
  repo="trainee-30251-fitops-ecr-$svc"
  image="$REGISTRY/$repo:$TAG"
  if [ -d "services/$svc" ]; then ctx="services/$svc"; elif [ -d "tools/$svc" ]; then ctx="tools/$svc"; else ctx="$svc"; fi
  [ -d "$ctx" ] || { echo "unknown image: $svc"; exit 1; }

  if aws ecr describe-images --region "$REGION" --repository-name "$repo" \
       --image-ids imageTag="$TAG" >/dev/null 2>&1; then
    echo "== $svc: $TAG already in ECR, not pushing again"
  else
    echo "== $svc: build $ctx and push $TAG"
    docker build --platform linux/amd64 --build-arg APP_VERSION="$TAG" -t "$image" "$ctx"
    docker push "$image"
  fi

  digest=$(aws ecr describe-images --region "$REGION" --repository-name "$repo" \
           --image-ids imageTag="$TAG" --query 'imageDetails[0].imageDigest' --output text)
  echo "   $svc -> $digest"

  # rewrite the 2 lines under "- name: fitops/<svc>" in the overlay
  awk -v svc="fitops/$svc" -v name="$REGISTRY/$repo" -v dig="$digest" '
    $0 ~ "- name: "svc"$" { print; skip=2;
      print "    newName: " name; print "    digest: " dig; next }
    skip > 0 { skip--; next }
    { print }' "$OVERLAY" > "$OVERLAY.tmp" && mv "$OVERLAY.tmp" "$OVERLAY"
done

echo
echo "Overlay pinned to tag $TAG. Check it:  git diff $OVERLAY"
