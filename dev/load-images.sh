#!/usr/bin/env bash
# Builds the FitOps images inside the DEV VM and imports them into k3s with the tag "dev".
# Used until Jenkins builds the images (Week 3). Run inside the VM:
#   sudo bash /vagrant/dev/load-images.sh                  all five images
#   sudo bash /vagrant/dev/load-images.sh class-service    only one
set -euo pipefail
REPO_DIR="${REPO_DIR:-/vagrant}"
ALL=(member-service membership-service class-service notification-service frontend)
if [ "$#" -gt 0 ]; then SERVICES=("$@"); else SERVICES=("${ALL[@]}"); fi
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo" >&2; exit 1; }

for s in "${SERVICES[@]}"; do
  if [ "$s" = frontend ]; then ctx="$REPO_DIR/frontend"; else ctx="$REPO_DIR/services/$s"; fi
  [ -d "$ctx" ] || { echo "Unknown service: $s" >&2; exit 1; }
  echo "== build fitops/$s:dev"
  docker build -q --build-arg APP_VERSION=dev -t "fitops/$s:dev" "$ctx"
  echo "== import into k3s"
  docker save "fitops/$s:dev" | k3s ctr images import - >/dev/null
done

echo "== images in k3s"
k3s ctr images ls -q | grep 'fitops/' || true

# Restart the deployments that already exist, so they use the new images
for s in "${SERVICES[@]}"; do
  if kubectl -n fitops-dev get deployment "$s" >/dev/null 2>&1; then
    kubectl -n fitops-dev rollout restart "deployment/$s"
  fi
done
