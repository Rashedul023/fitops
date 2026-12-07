#!/usr/bin/env bash
# Run automatically by Vagrant on the first "vagrant up" and on "vagrant provision".
# It only calls dev/setup-dev.sh with every step, so automatic and manual setup are identical.
set -euo pipefail

echo "=== FitOps DEV provisioning started $(date -Is) ==="
free -h | sed -n 1,2p
nproc | xargs echo "vCPUs:"

# tr strips Windows line endings in case the file was saved with CRLF.
bash <(tr -d '\r' < /vagrant/dev/setup-dev.sh) --all

echo "=== FitOps DEV provisioning finished $(date -Is) ==="
echo "Full log: /var/log/fitops-setup.log"
