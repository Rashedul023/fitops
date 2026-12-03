# DR-7 · DEV environment: Vagrant VM with an automatic and a manual install script

**Status:** Accepted · Thu 3 Dec 2026

**Problem.** DEV must be rebuildable from code on my laptop (Windows, 16 GB) and built the same way as PROD.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Vagrant + shell script** (chosen) | No new tool; same install script as PROD; real VM; `vagrant destroy && vagrant up` rebuilds it | Keeping scripts safe to re-run is my job |
| Vagrant + Ansible | Idempotent by design | A new tool to learn now |
| k3d / kind in Docker Desktop | Light and fast | Not a real server; networking and storage differ from PROD |
| Multipass + cloud-init | Same format as EC2 | Less reliable on Windows next to VirtualBox |

**Decision.** `dev/Vagrantfile` creates an Ubuntu 24.04 VM (4 vCPU, 8 GB, `192.168.56.10`). Two scripts install it, sharing the same steps:

| Script | Runs | Job |
| --- | --- | --- |
| `dev/provision.sh` | Automatically on `vagrant up` | Calls `setup-dev.sh` with every step; logs to `/var/log/fitops-setup.log` |
| `dev/setup-dev.sh` | By hand inside a fresh VM: `sudo bash /vagrant/dev/setup-dev.sh` | Installs packages, Docker, kubectl, kustomize, helm, flux CLI, k3s (through `scripts/install-k3s-flux.sh`, the same script PROD's cloud-init runs), DEV secrets, Flux and Jenkins; `--step NAME` repeats one step, `--check` shows what is missing |

Both use `set -euo pipefail`, pinned versions in `dev/versions.env`, and check before each action, so they can run again safely.

**Why.** No new tool; I know bash. Automatic provisioning sometimes fails half-way (network, package mirror, timeout); a manual installer with the same steps finishes or repairs it without destroying the VM. One k3s + Flux script for both environments means DEV really tests how PROD is built.

**Consequences.** Idempotency is my responsibility in the scripts. `provision.sh` stays a thin wrapper so the two paths can never drift apart. Docker Desktop should be stopped while the VM runs to save laptop memory.
