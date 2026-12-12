#!/bin/bash
# Phase 3: prove each packaged add-on works, then clean up.
#   CoreDNS + flannel      -> curl a Service by DNS name from another pod
#   Traefik + ServiceLB    -> curl the Ingress on the node's port 80
#   local-path-provisioner -> PVC binds and a pod can write to it
# Everything lives in one throwaway namespace that is deleted on exit.
set -euo pipefail

export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
NS="smoke-test"
INGRESS_HOST="smoke.homelab.local"
FAILED=0

cleanup() {
  echo ">> deleting namespace ${NS}"
  kubectl delete namespace "${NS}" --ignore-not-found --wait=false >/dev/null
}
trap cleanup EXIT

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

retry() {
  local attempts="$1"
  shift
  local i
  for ((i = 1; i <= attempts; i++)); do
    if "$@"; then
      return 0
    fi
    sleep 3
  done
  return 1
}

echo ">> creating test objects in namespace ${NS}"
kubectl apply -f - <<MANIFEST
apiVersion: v1
kind: Namespace
metadata:
  name: ${NS}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: ${NS}
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
        - name: nginx
          image: nginx:1.29-alpine
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: 20m
              memory: 32Mi
            limits:
              cpu: 200m
              memory: 64Mi
          readinessProbe:
            httpGet:
              path: /
              port: 80
          livenessProbe:
            httpGet:
              path: /
              port: 80
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: ${NS}
spec:
  selector:
    app: web
  ports:
    - port: 80
      targetPort: 80
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web
  namespace: ${NS}
spec:
  ingressClassName: traefik
  rules:
    - host: ${INGRESS_HOST}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: web
                port:
                  number: 80
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data
  namespace: ${NS}
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 64Mi
---
apiVersion: v1
kind: Pod
metadata:
  name: writer
  namespace: ${NS}
spec:
  containers:
    - name: writer
      image: busybox:1.37
      command: ["sh", "-c", "echo ok > /data/proof && sleep 3600"]
      resources:
        requests:
          cpu: 10m
          memory: 16Mi
        limits:
          cpu: 100m
          memory: 32Mi
      readinessProbe:
        exec:
          command: ["test", "-f", "/data/proof"]
      livenessProbe:
        exec:
          command: ["test", "-f", "/data/proof"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: data
MANIFEST

check "deployment web is available" \
  kubectl -n "${NS}" rollout status deployment/web --timeout=180s

check "CoreDNS + flannel: Service reachable by DNS name from another pod" \
  kubectl -n "${NS}" run dns-client --image=busybox:1.37 --restart=Never --rm -i --quiet -- \
  wget -q -T 10 -O /dev/null "http://web.${NS}.svc.cluster.local"

check "Traefik + ServiceLB: Ingress answers on node port 80" \
  retry 20 curl -fsS -m 5 -o /dev/null -H "Host: ${INGRESS_HOST}" http://127.0.0.1/

check "local-path: writer pod is Ready (file written to the volume)" \
  kubectl -n "${NS}" wait --for=condition=Ready pod/writer --timeout=180s

check "local-path: PVC is Bound" \
  sh -c "kubectl -n ${NS} get pvc data -o jsonpath='{.status.phase}' | grep -q Bound"

if [[ "${FAILED}" -ne 0 ]]; then
  echo
  echo "one or more checks failed. Objects are still being deleted; re-run to debug with:" >&2
  echo "  kubectl -n ${NS} get all,ingress,pvc" >&2
  exit 1
fi
echo
echo "all add-ons work. Next: ./bootstrap/10-argocd.sh"
