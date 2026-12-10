#!/usr/bin/env bash
# Installs a pinned k3s and Flux, then points Flux at clusters/<ENVIRONMENT> in Git.
# Shared by DEV (dev/setup-dev.sh) and PROD (EC2 cloud-init). Safe to run again.
#
# Required env: K3S_VERSION, FLUX_VERSION, ENVIRONMENT (dev|prod), REPO_URL
# Optional env: REPO_BRANCH (default main)
#               FLUX_KEY_FILE      private read-only deploy key; if missing, Flux is installed
#                                  but not connected to Git (add the key and run again)
#               NODE_IP            node IP to use (DEV: 192.168.56.10, the host-only network)
#               K3S_EXTRA_CONFIG   extra lines for /etc/rancher/k3s/config.yaml (PROD: kubelet reserves)
set -euo pipefail

: "${K3S_VERSION:?K3S_VERSION is required}"
: "${FLUX_VERSION:?FLUX_VERSION is required}"
: "${ENVIRONMENT:?ENVIRONMENT is required (dev or prod)}"
: "${REPO_URL:?REPO_URL is required}"
REPO_BRANCH="${REPO_BRANCH:-main}"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
export PATH="/usr/local/bin:$PATH"

log()  { echo "[install-k3s-flux] $*"; }
warn() { echo "[install-k3s-flux] WARNING: $*" >&2; }

[ "$(id -u)" -eq 0 ] || { echo "Run as root (sudo)." >&2; exit 1; }

write_k3s_config() {
  mkdir -p /etc/rancher/k3s
  {
    echo 'write-kubeconfig-mode: "0644"'
    echo 'secrets-encryption: true'
    if [ -n "${NODE_IP:-}" ]; then
      local iface
      iface=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '{split($4,a,"/"); if (a[1]==ip) {print $2; exit}}')
      if [ -z "$iface" ]; then
        echo "NODE_IP $NODE_IP is not on any network interface (is the host-only network up?)" >&2
        exit 1
      fi
      echo "node-ip: \"$NODE_IP\""
      echo "flannel-iface: \"$iface\""
    fi
    if [ -n "${K3S_EXTRA_CONFIG:-}" ]; then echo "$K3S_EXTRA_CONFIG"; fi
  } > /etc/rancher/k3s/config.yaml
  log "k3s config:"; sed 's/^/    /' /etc/rancher/k3s/config.yaml
}

install_k3s() {
  if command -v k3s >/dev/null 2>&1 && k3s --version | grep -qF "$K3S_VERSION"; then
    log "k3s $K3S_VERSION already installed"
    systemctl is-active --quiet k3s || systemctl start k3s
  else
    write_k3s_config
    log "installing k3s $K3S_VERSION"
    curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="$K3S_VERSION" sh -
  fi

  log "waiting for the node to be Ready"
  for _ in $(seq 1 60); do
    kubectl get nodes 2>/dev/null | grep -q ' Ready' && break
    sleep 5
  done
  kubectl wait --for=condition=Ready node --all --timeout=180s
  kubectl get nodes -o wide
}

install_flux_cli() {
  if command -v flux >/dev/null 2>&1 && flux version --client 2>/dev/null | grep -qF "v$FLUX_VERSION"; then
    log "flux CLI v$FLUX_VERSION already installed"
    return
  fi
  log "installing flux CLI v$FLUX_VERSION"
  local tmp; tmp=$(mktemp -d)
  curl -sfL "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/flux_${FLUX_VERSION}_linux_amd64.tar.gz" \
    | tar -xz -C "$tmp" flux
  install -m 0755 "$tmp/flux" /usr/local/bin/flux
  rm -rf "$tmp"
}

install_flux_controllers() {
  log "installing Flux controllers (flux install is idempotent)"
  flux install --namespace=flux-system --timeout=15m   # first boot downloads the images
  flux check --timeout=10m
}

connect_flux_to_git() {
  if [ -z "${FLUX_KEY_FILE:-}" ] || [ ! -s "${FLUX_KEY_FILE}" ]; then
    warn "no deploy key at '${FLUX_KEY_FILE:-<unset>}'. Flux is installed but not connected to Git."
    warn "Add the key, then run this step again."
    return 0
  fi

  log "connecting Flux to $REPO_URL ($REPO_BRANCH) path ./clusters/$ENVIRONMENT"
  # --export + kubectl apply: create or update, and never block provisioning.
  flux create secret git fitops-repo \
    --namespace=flux-system --url="$REPO_URL" \
    --private-key-file="$FLUX_KEY_FILE" --export | kubectl apply -f -

  flux create source git fitops \
    --namespace=flux-system --url="$REPO_URL" --branch="$REPO_BRANCH" \
    --secret-ref=fitops-repo --interval=1m --export | kubectl apply -f -

  flux create kustomization fitops-cluster \
    --namespace=flux-system --source=GitRepository/fitops \
    --path="./clusters/$ENVIRONMENT" --prune=true --interval=5m --export | kubectl apply -f -

  if ! flux reconcile kustomization fitops-cluster --with-source --timeout=2m; then
    warn "first sync did not finish. Check: flux get sources git; flux logs --level=error"
    warn "Common causes: deploy key not added on GitHub, or ./clusters/$ENVIRONMENT not merged to $REPO_BRANCH yet."
  fi
  flux get sources git || true
  flux get kustomizations || true
}

install_k3s
install_flux_cli
install_flux_controllers
connect_flux_to_git
log "done"
