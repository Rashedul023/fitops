#!/usr/bin/env bash
# Secret gate (CP3 correction 3.4): fails the build if a file in Git holds a secret
# (AWS keys, private keys, GitHub tokens ...). It scans the checked-out source, so it
# covers every committed file, not only what ends up in an image. Values are masked.
#   bash ci/secret-scan.sh
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
mkdir -p reports

echo "== trivy secret scan of the source (commit $(git rev-parse --short=7 HEAD))"
trivy fs --cache-dir "${TRIVY_CACHE_DIR:-$HOME/.cache/trivy}" --no-progress \
  --scanners secret --exit-code 1 \
  --skip-dirs .git --skip-dirs '**/node_modules' --skip-dirs reports --skip-dirs .build \
  . 2>&1 | tee reports/trivy-secrets.txt
rc=${PIPESTATUS[0]}

if [ "$rc" -eq 1 ]; then
  echo "BLOCKED by the secret scan: a file in Git holds a secret (see reports/trivy-secrets.txt)."
  echo "Fix: delete it from the file, rotate the secret (it is in Git history now), keep it in Parameter Store."
  exit 1
elif [ "$rc" -ne 0 ]; then
  echo "Trivy could not run the secret scan (exit $rc)"; exit "$rc"
fi
echo "Secret scan passed: no secrets in the source."
