#!/usr/bin/env bash
# Prints the images this build must handle, space-separated (stdout); explanations go to stderr.
#   - SERVICES set by hand (Build with Parameters)  -> exactly those
#   - main      -> what changed since the last successful main build
#   - a branch  -> what the branch changes compared with main (what its PR would merge)
#   - Jenkinsfile or ci/ changed, or no base to compare with -> all images
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh

if [ -n "${SERVICES:-}" ]; then
  echo "chosen by hand: $SERVICES" >&2
  echo "$SERVICES"; exit 0
fi

# Jenkins' own promotion commits (ci/promote.sh) only change overlay digests: nothing to build
if [ "$(git log -1 --format=%an)" = "FitOps CI" ]; then
  echo "promotion commit made by Jenkins: nothing to build" >&2
  echo ""; exit 0
fi

if [ "${BRANCH_NAME:-}" = main ]; then
  base="${GIT_PREVIOUS_SUCCESSFUL_COMMIT:-}"
  echo "main: comparing with the last successful build (${base:-none})" >&2
else
  # Jenkins fetched only this branch; fetch main with the same read-only key
  GIT_SSH_COMMAND="ssh -i ${GIT_KEY:?} -o IdentitiesOnly=yes" \
    git fetch --quiet --no-tags origin +refs/heads/main:refs/remotes/origin/main
  base=$(git merge-base origin/main HEAD)
  echo "branch ${BRANCH_NAME:-?}: comparing with main at ${base:0:7}" >&2
fi

if [ -z "$base" ] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "no commit to compare with: all images" >&2
  echo "$ALL_IMAGES"; exit 0
fi

changed=$(git diff --name-only "$base" HEAD)
if grep -qE '^(Jenkinsfile|ci/)' <<<"$changed"; then
  echo "the pipeline itself changed: all images" >&2
  echo "$ALL_IMAGES"; exit 0
fi

out=""
for img in $ALL_IMAGES; do
  dir="$(context_of "$img")/"
  if grep -q "^${dir}" <<<"$changed"; then out="$out $img"; fi
done
list="${out# }"
echo "changed: ${list:-(none)}" >&2
echo "$list"
