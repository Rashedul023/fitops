#!/usr/bin/env bash
# Unit tests for each image, inside a throw-away container made FROM the same base image
# as its Dockerfile (same Python/Node version as production). Nothing is installed in the
# VM and nothing is written back into the workspace.
#   bash ci/test.sh member-service class-service ...
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
source ci/lib.sh

for img in "$@"; do
  ctx=$(context_of "$img")
  base=$(awk 'toupper($1)=="FROM" {print $2; exit}' "$ctx/Dockerfile")
  case "$img" in
    class-service) cmd='npm ci --no-audit --no-fund && npm test' ;;
    frontend)      cmd='npm ci --no-audit --no-fund && npm run build' ;;   # no unit tests yet: the build must pass
    generator)     cmd='python -m py_compile generator.py && echo "generator.py compiles"' ;;
    *)             cmd='pip install --quiet --root-user-action=ignore -r requirements-dev.txt && python -m pytest -q -p no:cacheprovider' ;;
  esac

  echo "== test $img (in $base)"
  tar -C "$ctx" --exclude=node_modules --exclude=.venv --exclude=__pycache__ \
      --exclude=.pytest_cache --exclude=.env --exclude=dist -cf - . \
    | docker run --rm -i "$base" sh -c "mkdir -p /w && cd /w && tar -xf - && $cmd" 2>&1 \
    | tee "reports/test-$img.txt"
  echo "== test $img: passed"
done
