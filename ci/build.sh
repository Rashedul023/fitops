#!/usr/bin/env bash
# Builds each image ONCE, tagged with the commit: fitops-ci/<image>:<git sha>.
# This exact image is scanned next and, on main, pushed (no rebuild).
#   bash ci/build.sh member-service frontend ...
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh

for img in "$@"; do
  ctx=$(context_of "$img")
  echo "== build $img -> $LOCAL_REPO/$img:$TAG"
  # --pull --no-cache: newest base AND a fresh apt/apk upgrade (a cached upgrade step missed a glibc fix)
  docker build --pull --no-cache --build-arg APP_VERSION="$TAG" -t "$LOCAL_REPO/$img:$TAG" "$ctx"
done
docker images --filter "reference=$LOCAL_REPO/*:$TAG" --format 'table {{.Repository}}:{{.Tag}}\t{{.ID}}\t{{.Size}}'
