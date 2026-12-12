#!/bin/bash
# Phase 1: prove the cluster is up and record the memory baseline.
set -euo pipefail

export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
FAILED=0

check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS  ${label}"
  else
    echo "FAIL  ${label}"
    FAILED=1
  fi
}

check "k3s service is active" systemctl is-active k3s
check "node is Ready" kubectl wait --for=condition=Ready node --all --timeout=120s

for deploy in coredns local-path-provisioner metrics-server traefik; do
  check "kube-system/${deploy} rolled out" \
    kubectl -n kube-system rollout status "deployment/${deploy}" --timeout=180s
done

check "default StorageClass is local-path" \
  sh -c 'kubectl get storageclass local-path -o jsonpath="{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}" | grep -q true'

echo
kubectl get nodes -o wide
echo
kubectl get pods -A
echo
echo "== memory baseline (write these numbers into the Phase 1 note)"
free -h
kubectl top node 2>/dev/null || echo "kubectl top not ready yet; metrics-server needs about a minute"

if [[ "${FAILED}" -ne 0 ]]; then
  echo
  echo "one or more checks failed" >&2
  exit 1
fi
echo
echo "all checks passed. Next: ./host/04-smoke-test.sh"
