#!/usr/bin/env bash
# Pins an environment's overlay to the digests Jenkins just pushed (DR-25). Flux then deploys it.
#
#   Jenkins:  bash ci/promote.sh dev  reports/digests.txt --commit
#             bash ci/promote.sh prod reports/digests.txt --commit      (only after approval)
#             -> fresh clone of main, edit deploy/overlays/<env>/kustomization.yaml, commit as
#                "FitOps CI", push with the WRITE deploy key ($PROMOTE_KEY). Retries if main moved.
#   By hand:  bash ci/promote.sh dev reports/digests.txt
#             -> only edits the overlay in this checkout (you review and commit it yourself)
#
# reports/digests.txt lines: <image> <tag> <digest>   (written by ci/push.sh or ci/digests-for-tag.sh)
# Images that are not in the overlay (for example generator in DEV) are skipped.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
ENV_NAME=${1:?usage: promote.sh dev|prod <digests-file> [--commit]}
DIGESTS=${2:?usage: promote.sh dev|prod <digests-file> [--commit]}
MODE=${3:-}
case "$ENV_NAME" in dev|prod) ;; *) echo "environment must be dev or prod"; exit 1 ;; esac
[ -s "$DIGESTS" ] || { echo "no digests in $DIGESTS"; exit 1; }
DIGESTS="$(cd "$(dirname "$DIGESTS")" && pwd)/$(basename "$DIGESTS")"
OVERLAY="deploy/overlays/$ENV_NAME/kustomization.yaml"
REPO_URL=${REPO_URL:-git@github.com:Rashedul023/fitops.git}
TAG=$(awk 'NR==1 {print $2}' "$DIGESTS")
mkdir -p reports

# pin <overlay>: under each "  - name: fitops/<image>", replace its digest:/newTag: line
pin() {
  local file=$1 img tag dig
  sed -i 's/\r$//' "$file"
  while read -r img tag dig; do
    [ -n "${img:-}" ] || continue
    if ! grep -qx "  - name: fitops/${img}" "$file"; then
      echo "   $img: not in $ENV_NAME, skipped"; continue
    fi
    awk -v want="  - name: fitops/$img" -v dig="$dig" '
      $0 == want                      { inside = 1; print; next }
      inside && /^  - /               { inside = 0 }
      inside && /^[^ ]/               { inside = 0 }
      inside && /^    (digest|newTag):/ { print "    digest: " dig; inside = 0; next }
      { print }' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
    echo "   $img -> $tag ${dig:0:19}..."
  done < "$DIGESTS"
}

if [ "$MODE" != "--commit" ]; then
  echo "== pin $OVERLAY to $TAG (this checkout only)"
  pin "$OVERLAY"
  git --no-pager diff --stat -- "$OVERLAY"
  exit 0
fi

: "${PROMOTE_KEY:?missing (Jenkins credential github-promote-key)}"
export GIT_SSH_COMMAND="ssh -i $PROMOTE_KEY -o IdentitiesOnly=yes"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
ENV_UPPER=$(tr '[:lower:]' '[:upper:]' <<<"$ENV_NAME")

for attempt in 1 2 3; do
  rm -rf "$work/repo"
  git clone --quiet --depth 1 --branch main "$REPO_URL" "$work/repo"
  echo "== promote $TAG to $ENV_UPPER (attempt $attempt)"
  pin "$work/repo/$OVERLAY"
  if git -C "$work/repo" diff --quiet; then
    echo "$ENV_UPPER already runs these digests: nothing to commit" | tee "reports/promote-$ENV_NAME.txt"
    exit 0
  fi
  git -C "$work/repo" -c user.name="FitOps CI" -c user.email="fitops-ci@users.noreply.github.com" \
    commit --quiet -am "refs #660667 Promote $TAG to $ENV_UPPER (Jenkins ${JOB_NAME:-manual} #${BUILD_NUMBER:-0}${APPROVER:+, approved by $APPROVER})"
  if git -C "$work/repo" push --quiet origin HEAD:main; then
    echo "promoted to $ENV_UPPER: commit $(git -C "$work/repo" rev-parse --short=7 HEAD) on main" | tee "reports/promote-$ENV_NAME.txt"
    exit 0
  fi
  echo "push rejected (main moved meanwhile?), trying again"
  sleep 5
done
echo "could not push the promotion commit after 3 attempts"
exit 1
