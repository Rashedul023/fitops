#!/usr/bin/env bash
# After every build: remove this build's local images, so the VM disk does not fill up.
# Docker's build cache stays, so the next build is still fast.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 0
TAG=$(git rev-parse --short=7 HEAD)
docker images --format '{{.Repository}}:{{.Tag}}' | grep -E ":${TAG}\$" | grep -E '^(fitops-ci/|.*trainee-30251-fitops-ecr-)' \
  | xargs -r docker rmi -f >/dev/null 2>&1
docker image prune -f >/dev/null 2>&1
docker builder prune -af >/dev/null 2>&1   # builds use --no-cache, so the build cache only fills the disk
echo "cleanup done; disk: $(df -h / | awk 'NR==2{print $4" free of "$2}')"
