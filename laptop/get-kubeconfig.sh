#!/bin/bash
# Phase 2: run on the laptop (not on the homelab box).
# Copies the cluster-admin kubeconfig into its own file so it never mixes
# with other clusters in ~/.kube/config.
#
# usage: ./laptop/get-kubeconfig.sh [ssh-host] [api-address]
#   ssh-host     ssh target for the box             (default: homelab)
#   api-address  name or IP the laptop uses for it  (default: same as ssh-host)
set -euo pipefail

SSH_HOST="${1:-homelab}"
API_ADDRESS="${2:-${SSH_HOST}}"
TARGET="${HOME}/.kube/homelab.yaml"

mkdir -p "${HOME}/.kube"
TMP_FILE="$(mktemp)"
trap 'rm -f "${TMP_FILE}"' EXIT

ssh "${SSH_HOST}" 'cat /etc/rancher/k3s/k3s.yaml' > "${TMP_FILE}"

# k3s writes server 127.0.0.1 and names everything "default".
sed -i \
  -e "s#https://127.0.0.1:6443#https://${API_ADDRESS}:6443#" \
  -e 's/: default$/: homelab/' \
  "${TMP_FILE}"

install -m 0600 "${TMP_FILE}" "${TARGET}"
echo "written: ${TARGET} (server https://${API_ADDRESS}:6443)"
echo
echo "test:   kubectl --kubeconfig ${TARGET} get nodes"
echo "alias:  alias kh='kubectl --kubeconfig ${TARGET}'"
echo
echo "The address must be one of the tls-san entries written by host/02-install-k3s.sh"
echo "(short hostname, <hostname>.local, LAN IP, Tailscale IP), or kubectl fails with x509."
