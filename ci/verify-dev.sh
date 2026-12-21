#!/usr/bin/env bash
# main only, right after "promote.sh dev": makes Flux apply the new commit now, waits for each rollout,
# then checks two things: every DEV pod runs exactly the pushed digest, and the app answers with the
# new version over HTTP (http://192.168.56.10).
#   bash ci/verify-dev.sh member-service frontend ...
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh
NS=fitops-dev
DEV_URL=${DEV_URL:-http://192.168.56.10}
DIGESTS=reports/digests.txt

echo "== Flux: fetch and apply the promotion commit now (instead of waiting up to 5 min)"
flux reconcile source git fitops -n flux-system --timeout=3m
flux reconcile kustomization fitops-cluster -n flux-system --timeout=10m

for img in "$@"; do
  case "$img" in generator|exporter) echo "== $img: PROD-only CronJob, not in DEV"; continue ;; esac
  want=$(awk -v i="$img" '$1 == i {print $3}' "$DIGESTS")
  echo "== $img: wait for the rollout"
  kubectl -n "$NS" rollout status "deploy/$img" --timeout=6m

  # all running pods (not the ones shutting down) must use the pushed digest
  ids=""
  for _ in $(seq 1 24); do
    ids=$(kubectl -n "$NS" get pods -l "app=$img" --field-selector=status.phase=Running \
          -o jsonpath='{range .items[*]}{.metadata.deletionTimestamp}{"|"}{.status.containerStatuses[0].imageID}{"\n"}{end}' \
          | awk -F'|' '$1 == "" {print $2}')
    if [ -n "$ids" ] && ! grep -qv "@${want}\$" <<<"$ids"; then break; fi
    sleep 5
  done
  if [ -z "$ids" ] || grep -qv "@${want}\$" <<<"$ids"; then
    echo "   $img: pods are not all on ${want}:"; echo "$ids"; exit 1
  fi
  echo "   $img: $(wc -l <<<"$ids") pod(s) run ${want:0:19}..."
  wait_for_version "$DEV_URL" "$img" "$TAG" 300
done
echo "DEV verified: $TAG ($*), same digests as in ECR" | tee reports/verify-dev.txt
