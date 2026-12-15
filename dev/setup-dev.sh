#!/usr/bin/env bash
# Installs everything the FitOps DEV VM needs. Every step checks before acting, so it is safe to run again.
#
#   sudo bash /vagrant/dev/setup-dev.sh             all steps, then --check
#   sudo bash /vagrant/dev/setup-dev.sh --step k3s  one step (to repair it)
#   sudo bash /vagrant/dev/setup-dev.sh --check     show what is installed and running
#   sudo bash /vagrant/dev/setup-dev.sh --list      list the steps
#
# Vagrant runs it automatically through dev/provision.sh. Log: /var/log/fitops-setup.log
set -euo pipefail

REPO_DIR="${REPO_DIR:-/vagrant}"
LOG=/var/log/fitops-setup.log
STEPS=(packages docker k3s tools jenkins secrets users)

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo: sudo bash $REPO_DIR/dev/setup-dev.sh $*" >&2; exit 1; }
[ -f "$REPO_DIR/dev/versions.env" ] || { echo "$REPO_DIR/dev/versions.env not found. Is the repo synced to $REPO_DIR?" >&2; exit 1; }

# Load pinned versions (strip CRLF in case the file was saved on Windows).
set -a
# shellcheck disable=SC1090
source <(tr -d '\r' < "$REPO_DIR/dev/versions.env")
set +a

export DEBIAN_FRONTEND=noninteractive
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
export PATH="/usr/local/bin:$PATH"

# Log everything to the console and the log file.
exec > >(tee -a "$LOG") 2>&1

log()  { echo "[setup-dev] $*"; }
warn() { echo "[setup-dev] WARNING: $*"; }
apt_get() { apt-get -o DPkg::Lock::Timeout=600 -y "$@"; }   # waits for unattended-upgrades on first boot

# ---------------------------------------------------------------- steps

step_packages() {
  apt_get update
  apt_get install ca-certificates curl gnupg jq git unzip make htop net-tools tree
  timedatectl set-timezone Asia/Dhaka || true
}

step_docker() {
  if command -v docker >/dev/null 2>&1; then
    log "Docker already installed: $(docker --version)"
  else
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    # shellcheck disable=SC1091
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
      > /etc/apt/sources.list.d/docker.list
    apt_get update
    apt_get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin
  fi
  systemctl enable --now docker
  usermod -aG docker vagrant 2>/dev/null || true
}

step_k3s() {
  # k3s + Flux with the same installer PROD uses. kubectl comes with k3s.
  ENVIRONMENT=dev \
  FLUX_KEY_FILE="$REPO_DIR/dev/.secrets/flux-deploy-key" \
    bash <(tr -d '\r' < "$REPO_DIR/scripts/install-k3s-flux.sh")
}

step_tools() {
  if command -v kustomize >/dev/null 2>&1 && kustomize version | grep -qF "v$KUSTOMIZE_VERSION"; then
    log "kustomize v$KUSTOMIZE_VERSION already installed"
  else
    log "installing kustomize v$KUSTOMIZE_VERSION"
    curl -sfL "https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2Fv${KUSTOMIZE_VERSION}/kustomize_v${KUSTOMIZE_VERSION}_linux_amd64.tar.gz" \
      | tar -xz -C /usr/local/bin kustomize
  fi

  if command -v helm >/dev/null 2>&1 && helm version --short | grep -qF "$HELM_VERSION"; then
    log "helm $HELM_VERSION already installed"
  else
    log "installing helm $HELM_VERSION"
    local tmp; tmp=$(mktemp -d)
    curl -sfL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" | tar -xz -C "$tmp"
    install -m 0755 "$tmp/linux-amd64/helm" /usr/local/bin/helm
    rm -rf "$tmp"
  fi
}

# AWS CLI v2: Jenkins pushes to ECR with it (it assumes role-ci first)
install_awscli() {
  if command -v aws >/dev/null 2>&1; then
    log "AWS CLI already installed: $(aws --version 2>&1 | cut -d' ' -f1)"
    return 0
  fi
  log "installing AWS CLI v2"
  local tmp; tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/awscliv2.zip" "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
  unzip -q "$tmp/awscliv2.zip" -d "$tmp"
  "$tmp/aws/install"
  rm -rf "$tmp"
}

# Trivy: pinned version, checked against the release's checksum file before install
install_trivy() {
  if command -v trivy >/dev/null 2>&1 && trivy --version 2>/dev/null | grep -qF "Version: ${TRIVY_VERSION}"; then
    log "Trivy ${TRIVY_VERSION} already installed"
    return 0
  fi
  log "installing Trivy ${TRIVY_VERSION}"
  local tmp f base
  tmp=$(mktemp -d)
  f="trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz"
  base="https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}"
  curl -fsSL -o "$tmp/$f" "$base/$f"
  curl -fsSL -o "$tmp/checksums.txt" "$base/trivy_${TRIVY_VERSION}_checksums.txt"
  (cd "$tmp" && grep " ${f}\$" checksums.txt | sha256sum -c -)     # stops here if the file was changed
  tar -xzf "$tmp/$f" -C "$tmp" trivy
  install -m 0755 "$tmp/trivy" /usr/local/bin/trivy
  rm -rf "$tmp"
}

# DEV pulls the SAME images from ECR as PROD (DR-25): the Secret "ecr-pull" in fitops-dev is
# refreshed by a systemd timer (2 min after boot, then every 6 h), using the CI user -> role-ci.
install_dev_ecr_pull() {
  local env_src="$REPO_DIR/dev/.secrets/jenkins.env"
  if [ ! -f "$env_src" ]; then
    warn "dev/.secrets/jenkins.env missing: DEV cannot pull images from ECR yet"
    return 0
  fi
  install -d -m 700 /etc/fitops
  grep -E '^AWS_CI_(ACCESS_KEY_ID|SECRET_ACCESS_KEY)=' "$env_src" | tr -d '\r' > /etc/fitops/ci-aws.env
  chmod 600 /etc/fitops/ci-aws.env
  tr -d '\r' < "$REPO_DIR/dev/ecr-pull-secret.sh" > /usr/local/bin/fitops-dev-ecr-secret
  chmod 755 /usr/local/bin/fitops-dev-ecr-secret
  cat > /etc/systemd/system/fitops-dev-ecr-secret.service <<'UNIT'
[Unit]
Description=FitOps DEV: refresh the ECR pull Secret
After=k3s.service network-online.target
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/local/bin/fitops-dev-ecr-secret
UNIT
  cat > /etc/systemd/system/fitops-dev-ecr-secret.timer <<'UNIT'
[Unit]
Description=FitOps DEV: refresh the ECR pull Secret every 6 h
[Timer]
OnBootSec=2min
OnUnitActiveSec=6h
[Install]
WantedBy=timers.target
UNIT
  systemctl daemon-reload
  systemctl enable --now fitops-dev-ecr-secret.timer >/dev/null 2>&1
  if systemctl start fitops-dev-ecr-secret.service; then
    log "ecr-pull Secret ready in fitops-dev (refreshed every 6 h)"
  else
    warn "ecr-pull refresh failed: sudo journalctl -u fitops-dev-ecr-secret -n 30"
  fi
}

step_jenkins() {
  local jhome=/var/lib/jenkins
  local src="$REPO_DIR/dev/.secrets"
  local csec="$jhome/casc-secrets"
  local have_secrets=no
  # CI tool versions (TRIVY_VERSION, JENKINS_PLUGIN_MANAGER_VERSION)
  set -a
  # shellcheck disable=SC1090
  source <(tr -d '\r' < "$REPO_DIR/dev/jenkins/ci-versions.env")
  set +a
  if [ -f "$src/jenkins.env" ] && [ -f "$src/jenkins-deploy-key" ] && [ -f "$src/jenkins-deploy-key-rw" ]; then have_secrets=yes; fi

  # 1. Jenkins (as on Day 5). The service settings are a systemd drop-in, so a package
  #    upgrade never overwrites them. JCasC is switched on only when its secrets exist.
  mkdir -p /etc/systemd/system/jenkins.service.d
  {
    echo "[Service]"
    echo "Environment=\"JENKINS_PORT=${JENKINS_PORT}\""
    echo "Environment=\"JAVA_OPTS=-Djava.awt.headless=true -Xmx${JENKINS_HEAP} -Djenkins.install.runSetupWizard=false\""
    if [ "$have_secrets" = yes ]; then
      echo "Environment=\"CASC_JENKINS_CONFIG=${jhome}/casc.yaml\""
      echo "Environment=\"SECRETS=${csec}\""
    fi
  } > /etc/systemd/system/jenkins.service.d/override.conf

  if dpkg -s jenkins >/dev/null 2>&1; then
    log "Jenkins already installed: $(dpkg-query -W -f='${Version}' jenkins)"
  else
    apt_get install fontconfig openjdk-21-jre
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL "$JENKINS_KEY_URL" -o /etc/apt/keyrings/jenkins-keyring.asc
    echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
      > /etc/apt/sources.list.d/jenkins.list
    apt_get update
    apt_get install jenkins
  fi

  # 2. Tools the pipeline calls
  install_awscli
  install_trivy

  # 3. Plugins from dev/jenkins/plugins.txt (Jenkins must be stopped while they are installed)
  systemctl stop jenkins 2>/dev/null || true
  local jpm="/opt/jenkins-plugin-manager-${JENKINS_PLUGIN_MANAGER_VERSION}.jar"
  if [ ! -f "$jpm" ]; then
    curl -fsSL -o "$jpm" \
      "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/${JENKINS_PLUGIN_MANAGER_VERSION}/jenkins-plugin-manager-${JENKINS_PLUGIN_MANAGER_VERSION}.jar"
  fi
  tr -d '\r' < "$REPO_DIR/dev/jenkins/plugins.txt" > /tmp/fitops-plugins.txt
  install -d -o jenkins -g jenkins "$jhome/plugins"
  java -jar "$jpm" --war /usr/share/java/jenkins.war \
    --plugin-download-directory "$jhome/plugins" \
    --plugin-file /tmp/fitops-plugins.txt
  chown -R jenkins:jenkins "$jhome/plugins"
  log "plugins installed: $(find "$jhome/plugins" -maxdepth 1 -name '*.jpi' | wc -l) (with their dependencies)"

  # 4. Configuration as code and its secrets (files only the jenkins user can read)
  if [ "$have_secrets" = yes ]; then
    tr -d '\r' < "$REPO_DIR/dev/jenkins/casc.yaml" > "$jhome/casc.yaml"
    chown jenkins:jenkins "$jhome/casc.yaml"
    install -d -m 700 -o jenkins -g jenkins "$csec"
    local line k
    while IFS= read -r line; do
      [[ -z "${line// }" || "$line" =~ ^[[:space:]]*# ]] && continue
      k=${line%%=*}
      printf '%s' "${line#*=}" > "$csec/$k"                  # everything after the first "="
    done < <(tr -d '\r' < "$src/jenkins.env")
    tr -d '\r' < "$src/jenkins-deploy-key" > "$csec/github-deploy-key"
    tr -d '\r' < "$src/jenkins-deploy-key-rw" > "$csec/github-promote-key"   # write key: promotions only (DR-25)
    chown -R jenkins:jenkins "$csec"
    chmod 600 "$csec"/*
    log "JCasC on: $jhome/casc.yaml, secrets: $(find "$csec" -type f -printf '%f ' )"
  else
    warn "dev/.secrets/jenkins.env, jenkins-deploy-key or jenkins-deploy-key-rw missing: Jenkins starts WITHOUT the FitOps config."
    warn "Create them (see dev/jenkins/jenkins.env.example), then run: sudo bash $REPO_DIR/dev/setup-dev.sh --step jenkins"
  fi

  # 5. Trust github.com for the jenkins user, only if the key matches GitHub's published fingerprint
  install -d -m 700 -o jenkins -g jenkins "$jhome/.ssh"
  if ! grep -q '^github.com ssh-ed25519' "$jhome/.ssh/known_hosts" 2>/dev/null; then
    local hk; hk=$(ssh-keyscan -t ed25519 github.com 2>/dev/null)
    if ssh-keygen -lf <(echo "$hk") | grep -qF 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU'; then
      echo "$hk" >> "$jhome/.ssh/known_hosts"
      log "github.com host key added for jenkins (fingerprint checked)"
    else
      warn "github.com host key did not match GitHub's published fingerprint: NOT trusted"
    fi
  fi
  chown -R jenkins:jenkins "$jhome/.ssh"
  chmod 600 "$jhome/.ssh/known_hosts" 2>/dev/null || true

  # 6. Docker for builds, then start and wait
  getent group docker >/dev/null && usermod -aG docker jenkins
  systemctl daemon-reload
  systemctl enable jenkins
  systemctl restart jenkins

  log "waiting for Jenkins on port $JENKINS_PORT (up to 5 minutes)"
  local code=000
  for _ in $(seq 1 60); do
    code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${JENKINS_PORT}/login" || true)
    [ "$code" = 200 ] && break
    sleep 5
  done
  if [ "$code" = 200 ]; then
    log "Jenkins is up: http://${NODE_IP}:${JENKINS_PORT}  (user admin, password in dev/.secrets/jenkins.env)"
  else
    warn "Jenkins did not answer yet (HTTP $code). Check: sudo journalctl -u jenkins -n 80"
  fi

  # 7. Download Trivy's vulnerability database now, so the first build does not wait for it
  sudo -u jenkins trivy image --download-db-only --no-progress --cache-dir "$jhome/.cache/trivy" \
    || warn "Trivy DB download failed (the first build will try again)"

  # 8. DEV pulls the same images from ECR as PROD (DR-25)
  install_dev_ecr_pull
}

step_secrets() {
  local file="$REPO_DIR/dev/secrets.env"
  if [ ! -f "$file" ]; then
    warn "$file not found. Copy dev/secrets.env.example to dev/secrets.env, fill it in, then run: --step secrets"
    return 0
  fi
  kubectl create namespace fitops-dev --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n fitops-dev create secret generic fitops-secrets \
    --from-env-file=<(tr -d '\r' < "$file" | grep -Ev '^\s*(#|$)') \
    --dry-run=client -o yaml | kubectl apply -f -
  log "Secret fitops-dev/fitops-secrets has keys: $(kubectl -n fitops-dev get secret fitops-secrets -o json | jq -r '.data | keys | join(", ")')"
}

step_users() {
  # kubectl access without sudo for vagrant, and for jenkins (it verifies DEV deploys later).
  local u home
  for u in vagrant jenkins; do
    id "$u" >/dev/null 2>&1 || continue
    home=$(getent passwd "$u" | cut -d: -f6)
    mkdir -p "$home/.kube"
    cp /etc/rancher/k3s/k3s.yaml "$home/.kube/config"
    chown -R "$u:" "$home/.kube"
    chmod 600 "$home/.kube/config"
    log "kubeconfig copied for $u"
  done
  if ! grep -q 'FitOps shell helpers' /home/vagrant/.bashrc; then
    cat >> /home/vagrant/.bashrc <<'RC'
# FitOps shell helpers
source <(kubectl completion bash)
source <(flux completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
RC
  fi
}

# ---------------------------------------------------------------- check

check() {
  set +e
  local ok="OK  " no="MISS" bad="FAIL" wait="WAIT" problems=0
  row() { printf '  %-5s %-12s %s\n' "$1" "$2" "$3"; if [[ "$1" =~ ^(MISS|FAIL) ]]; then problems=$((problems + 1)); fi; }
  echo
  echo "FitOps DEV VM check  ($(date '+%Y-%m-%d %H:%M'))"
  echo "  ----------------------------------------------------------------"
  command -v docker >/dev/null && row "$ok" docker "$(docker --version | cut -d, -f1)" || row "$no" docker "not installed"
  command -v k3s >/dev/null && row "$ok" k3s "$(k3s --version | head -1 | awk '{print $3}')" || row "$no" k3s "not installed"

  # node: OK only when the node is Ready
  if kubectl get nodes >/dev/null 2>&1; then
    local nstat ninfo
    nstat=$(kubectl get nodes --no-headers | awk 'NR==1{print $2}')
    ninfo="$(kubectl get nodes --no-headers | awk 'NR==1{print $1" "$2}') ip=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[0].address}')"
    if [ "$nstat" = "Ready" ]; then row "$ok" node "$ninfo"; else row "$bad" node "$ninfo"; fi
  else row "$no" node "kubectl cannot reach the cluster"; fi

  command -v flux >/dev/null && row "$ok" flux "$(flux version --client 2>/dev/null | awk '{print $2}')" || row "$no" flux "not installed"

  # flux-sync: OK only when the Kustomization is Ready=True; False = FAIL; Unknown = still reconciling
  if kubectl -n flux-system get kustomization fitops-cluster >/dev/null 2>&1; then
    local fready fmsg
    fready=$(kubectl -n flux-system get kustomization fitops-cluster -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
    fmsg=$(kubectl -n flux-system get kustomization fitops-cluster -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}' | cut -c1-70)
    case "$fready" in
      True)  row "$ok"   flux-sync "Ready: $fmsg" ;;
      False) row "$bad"  flux-sync "$fmsg" ;;
      *)     row "$wait" flux-sync "${fready:-no status yet}: ${fmsg:-reconciling, run --check again in a minute}" ;;
    esac
  else row "$no" flux-sync "not connected to Git (deploy key missing?)"; fi

  command -v kustomize >/dev/null && row "$ok" kustomize "$(kustomize version)" || row "$no" kustomize "not installed"
  command -v helm >/dev/null && row "$ok" helm "$(helm version --short)" || row "$no" helm "not installed"
  command -v java >/dev/null && row "$ok" java "$(java -version 2>&1 | head -1)" || row "$no" java "not installed"
  if systemctl is-active --quiet jenkins; then
    jcode=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${JENKINS_PORT}/login")
    if [ "$jcode" = 200 ]; then row "$ok" jenkins "active, http://${NODE_IP}:${JENKINS_PORT} (HTTP 200)"
    else row "${wait:-WAIT}" jenkins "active, HTTP $jcode (still starting?)"; fi
  else row "${bad:-FAIL}" jenkins "not running"; fi
  if grep -q CASC_JENKINS_CONFIG /etc/systemd/system/jenkins.service.d/override.conf 2>/dev/null; then
    row "$ok" jcasc "on, $(find /var/lib/jenkins/plugins -maxdepth 1 -name '*.jpi' | wc -l) plugins"
  else row "$no" jcasc "off (dev/.secrets/jenkins.env or jenkins-deploy-key missing)"; fi
  if command -v trivy >/dev/null; then row "$ok" trivy "$(trivy --version 2>/dev/null | head -1)"
  else row "$no" trivy "not installed"; fi
  if command -v aws >/dev/null; then row "$ok" aws-cli "$(aws --version 2>&1 | cut -d' ' -f1)"
  else row "$no" aws-cli "not installed"; fi
  if kubectl -n fitops-dev get secret ecr-pull >/dev/null 2>&1; then
    row "$ok" ecr-pull "fitops-dev/ecr-pull present, timer $(systemctl is-active fitops-dev-ecr-secret.timer)"
  else row "$no" ecr-pull "fitops-dev/ecr-pull missing (DEV cannot pull from ECR)"; fi
  kubectl -n fitops-dev get secret fitops-secrets >/dev/null 2>&1 && row "$ok" secrets "fitops-dev/fitops-secrets present" || row "$no" secrets "fitops-dev/fitops-secrets missing"
  row "    " ports "$(ss -tlnH | awk '{print $4}' | grep -Eo ':(80|443|6443|'"${JENKINS_PORT}"')$' | sort -u | tr '\n' ' ')"
  row "    " memory "$(free -h | awk '/Mem:/{print "used "$3" of "$2}')"
  echo "  ----------------------------------------------------------------"
  if [ "$problems" -eq 0 ]; then echo "  All checks OK"; else echo "  $problems problem(s): see the MISS/FAIL rows"; fi
  echo
  set -e
}

# ---------------------------------------------------------------- main

run_step() {
  local s="$1"
  if [[ ! " ${STEPS[*]} " =~ \ ${s}\  ]]; then
    echo "Unknown step '$s'. Steps: ${STEPS[*]}" >&2; exit 1
  fi
  local t0=$SECONDS
  log "===== step: $s ====="
  "step_$s"
  log "===== step $s done in $((SECONDS - t0))s ====="
}

case "${1:---all}" in
  --all)   for s in "${STEPS[@]}"; do run_step "$s"; done; check ;;
  --step)  [ -n "${2:-}" ] || { echo "Usage: --step <${STEPS[*]}>" >&2; exit 1; }; run_step "$2" ;;
  --check) check ;;
  --list)  printf '%s\n' "${STEPS[@]}" ;;
  *)       echo "Usage: sudo bash $REPO_DIR/dev/setup-dev.sh [--all | --step NAME | --check | --list]" >&2; exit 1 ;;
esac
