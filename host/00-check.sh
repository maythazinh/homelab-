#!/bin/bash
# Phase 0: read-only report of the host. Changes nothing.
set -euo pipefail

section() { printf '\n== %s\n' "$1"; }

section "host"
hostname
. /etc/os-release && echo "${PRETTY_NAME}"
uname -r

section "addresses (the LAN address must be a router DHCP reservation)"
ip -4 -brief addr show scope global

section "memory"
free -h

section "disk /"
df -h /

section "swap (k3s tolerates swap; listed for the record)"
swapon --show || true

section "ufw (if active, 01-prep.sh adds the k3s rules)"
if command -v ufw >/dev/null 2>&1; then
  sudo -n ufw status 2>/dev/null || echo "run 'sudo ufw status' to see it"
else
  echo "ufw not installed"
fi

section "tailscale"
if command -v tailscale >/dev/null 2>&1; then
  tailscale ip -4 2>/dev/null || echo "tailscale installed but not connected"
else
  echo "tailscale not installed"
fi

section "k3s"
if command -v k3s >/dev/null 2>&1; then
  k3s --version | head -1
  systemctl is-active k3s || true
else
  echo "not installed"
fi
