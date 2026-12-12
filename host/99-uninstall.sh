#!/bin/bash
# Phase 4 rebuild drill: remove k3s completely.
# DESTRUCTIVE: deletes the cluster, every workload and all PVC data on this node.
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "run with sudo: sudo $0" >&2
  exit 1
fi

UNINSTALLER="/usr/local/bin/k3s-uninstall.sh"
if [[ ! -x "${UNINSTALLER}" ]]; then
  echo "k3s is not installed (${UNINSTALLER} not found)"
  exit 0
fi

HOST_SHORT="$(hostname -s)"
echo "This deletes the k3s cluster on '${HOST_SHORT}', all workloads and all PVC data"
echo "under /var/lib/rancher/k3s. It cannot be undone."
read -r -p "Type the hostname (${HOST_SHORT}) to continue: " ANSWER
if [[ "${ANSWER}" != "${HOST_SHORT}" ]]; then
  echo "aborted"
  exit 1
fi

"${UNINSTALLER}"
echo ">> k3s removed. Rebuild: sudo ./host/02-install-k3s.sh"
