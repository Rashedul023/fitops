#!/usr/bin/env bash
# Trivy gate (DR-24): fails the build if an image has a HIGH or CRITICAL vulnerability
# that has a fix. Unfixed ones are listed in the report but don't block.
# It also blocks a HIGH or CRITICAL secret (key, token) found inside an image (CP3 3.4).
# Accepted exceptions: .trivyignore (each with a reason and a review date).
# All images are scanned first, then the gate decides, so one report shows everything.
#   bash ci/scan.sh member-service frontend ...
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
source ci/lib.sh

blocked=""
for img in "$@"; do
  echo "== trivy $img ($LOCAL_REPO/$img:$TAG)"
  trivy image --cache-dir "${TRIVY_CACHE_DIR:-$HOME/.cache/trivy}" --no-progress \
    --scanners vuln,secret --severity HIGH,CRITICAL --ignore-unfixed \
    --ignorefile .trivyignore --exit-code 1 \
    "$LOCAL_REPO/$img:$TAG" 2>&1 | tee "reports/trivy-$img.txt"
  rc=${PIPESTATUS[0]}
  if [ "$rc" -eq 1 ]; then blocked="$blocked $img"
  elif [ "$rc" -ne 0 ]; then echo "Trivy could not scan $img (exit $rc)"; exit "$rc"; fi
done

if [ -n "$blocked" ]; then
  echo "BLOCKED by the Trivy gate (HIGH/CRITICAL vulnerability with a fix, or a secret in the image):$blocked"
  echo "Fix: update the package or base image named in reports/trivy-<image>.txt."
  exit 1
fi
echo "Trivy gate passed: $*"
