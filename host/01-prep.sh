#!/bin/bash
# Phase 0: bring packages up to date and open the firewall for k3s if ufw is on.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "run with sudo: sudo $0" >&2
  exit 1
fi

echo ">> apt update + full-upgrade"
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get full-upgrade -y
apt-get install -y curl

# Pods and services live in these two ranges (k3s defaults). With ufw on and
# no rule, CoreDNS is unreachable and every pod that resolves a name fails.
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q '^Status: active'; then
  echo ">> ufw is active: adding k3s rules"
  ufw allow 6443/tcp
  ufw allow from 10.42.0.0/16 to any
  ufw allow from 10.43.0.0/16 to any
else
  echo ">> ufw is not active: no firewall rules needed"
fi

if [[ -f /var/run/reboot-required ]]; then
  echo ">> reboot required. Run: sudo reboot   (then continue with 02-install-k3s.sh)"
else
  echo ">> no reboot required. Next: sudo ./host/02-install-k3s.sh"
fi
