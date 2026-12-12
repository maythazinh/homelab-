#!/bin/bash
# Phase 4: install Argo CD and hand the cluster over to Git.
# Run once on the box after host/03-verify.sh passes. Safe to re-run.
set -euo pipefail

export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo ">> installing Argo CD from ${SCRIPT_DIR}/argocd"
# Server-side apply: the Application CRDs exceed the client-side annotation limit.
kubectl apply --server-side --force-conflicts -k "${SCRIPT_DIR}/argocd"

echo ">> waiting for Argo CD"
kubectl -n argocd rollout status deployment/argocd-redis --timeout=300s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=300s
kubectl -n argocd rollout status deployment/argocd-server --timeout=300s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

echo ">> applying the root application"
kubectl apply -f "${SCRIPT_DIR}/root-app.yaml"

echo
echo "Argo CD now syncs https://github.com/maythazinh/homelab.git (branch main) about every 3 minutes."
echo
echo "watch:     kubectl -n argocd get applications -w"
echo "UI:        http://argocd.homelab.local   (add '<node LAN IP> argocd.homelab.local web.homelab.local' to the laptop hosts file)"
echo "user:      admin"
echo "password:  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo"
