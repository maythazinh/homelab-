#!/bin/bash
# Phase 1: write /etc/rancher/k3s/config.yaml and install the pinned k3s version.
# Safe to re-run: same version + same config is a no-op restart.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "run with sudo: sudo $0" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=host/versions.env
. "${SCRIPT_DIR}/versions.env"

CONFIG_DIR="/etc/rancher/k3s"
CONFIG_FILE="${CONFIG_DIR}/config.yaml"

# Addresses are read from the host instead of being committed: the repo is
# public and the Tailscale address is account-specific.
LAN_IP="$(ip -4 route get 1.1.1.1 | awk '{for (i = 1; i <= NF; i++) if ($i == "src") print $(i + 1)}')"
TS_IP=""
if command -v tailscale >/dev/null 2>&1; then
  TS_IP="$(tailscale ip -4 2>/dev/null | head -1 || true)"
fi
HOST_SHORT="$(hostname -s)"

if [[ -z "${LAN_IP}" ]]; then
  echo "could not detect the LAN address (no default route?)" >&2
  exit 1
fi

NEW_CONFIG="$(mktemp)"
trap 'rm -f "${NEW_CONFIG}"' EXIT
{
  echo "# Written by host/02-install-k3s.sh. Edit the script, not this file."
  echo 'write-kubeconfig-mode: "0644"'
  echo "tls-san:"
  echo "  - ${HOST_SHORT}"
  echo "  - ${HOST_SHORT}.local"
  echo "  - ${LAN_IP}"
  if [[ -n "${TS_IP}" ]]; then
    echo "  - ${TS_IP}"
  fi
} > "${NEW_CONFIG}"

echo ">> k3s version : ${K3S_VERSION}"
echo ">> LAN address : ${LAN_IP}"
echo ">> Tailscale   : ${TS_IP:-not connected (kubectl over Tailscale will fail TLS until re-run)}"
echo ">> ${CONFIG_FILE} will be:"
sed 's/^/     /' "${NEW_CONFIG}"

mkdir -p "${CONFIG_DIR}"
if [[ -f "${CONFIG_FILE}" ]] && ! cmp -s "${NEW_CONFIG}" "${CONFIG_FILE}"; then
  cp -p "${CONFIG_FILE}" "${CONFIG_FILE}.bak.$(date +%Y%m%d-%H%M%S)"
  echo ">> existing config differs: backup kept next to it"
fi
install -m 0644 "${NEW_CONFIG}" "${CONFIG_FILE}"

echo ">> installing k3s"
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${K3S_VERSION}" sh -

echo ">> done. Next: ./host/03-verify.sh"
