# homelab

Source of truth for a single-node k3s home lab: one mini PC (Intel N100, 8 GB RAM,
WiFi only, Ubuntu Server 26.04). Rebuilding the box from nothing means running the
scripts below in order; after that, every change to the cluster is a `git push`.

## How it is layered

Argo CD cannot install the thing it runs on, so there are two layers.

```
this repo (desired state)                    the box (actual state)
├── host/        bash, run with sudo   ────▶ packages, /etc/rancher/k3s/config.yaml, k3s
├── bootstrap/   run once              ────▶ Argo CD + the "root" Application
├── apps/        one Application each  ◀──── Argo CD pulls main about every 3 minutes
└── workloads/   manifests per app     ◀────   and applies what apps/ points to
```

| Layer | Folder | Applied by | When |
|---|---|---|---|
| Host | `host/` | you, on the box | first build, k3s upgrade, rebuild |
| Argo CD install | `bootstrap/argocd/` | `bootstrap/10-argocd.sh` once, then Argo CD itself | first build |
| Everything in the cluster | `apps/`, `workloads/` | Argo CD | every push to `main` |

Not in this repo: PVC data and the k3s datastore (`/var/lib/rancher/k3s`), kubeconfig,
node token, any secret. The repo is public.

## Build order

On the box:

```bash
git clone https://github.com/maythazinh/homelab.git && cd homelab

./host/00-check.sh                 # read-only report: addresses, RAM, disk, ufw, tailscale
sudo ./host/01-prep.sh             # apt full-upgrade; ufw rules only if ufw is active
sudo ./host/02-install-k3s.sh      # writes config.yaml (tls-san detected), installs pinned k3s
./host/03-verify.sh                # node Ready, add-ons rolled out, memory baseline
./host/04-smoke-test.sh            # DNS, Ingress and PVC work; cleans up after itself
./bootstrap/10-argocd.sh           # Argo CD + root app; from here Git drives the cluster
```

On the laptop:

```bash
./laptop/get-kubeconfig.sh homelab            # writes ~/.kube/homelab.yaml, separate from other clusters
alias kh='kubectl --kubeconfig ~/.kube/homelab.yaml'
kh -n argocd get applications                 # root, argocd, demo-web: Synced / Healthy
```

Before the first build, give the box a fixed address with a DHCP reservation on the
router. The API certificate and the laptop kubeconfig both depend on it.

## What runs

| Component | Source | Notes |
|---|---|---|
| k3s | `host/versions.env` | single server, SQLite datastore, packaged Traefik, ServiceLB, local-path, metrics-server |
| Argo CD | `bootstrap/argocd/` | upstream install at a pinned tag; dex, notifications and applicationset removed for an 8 GB node; plain HTTP behind Traefik |
| demo-web | `workloads/demo-web/` | nginx behind an Ingress; exists to prove the Git-to-pod loop |

Names used by the Ingresses (`argocd.homelab.local`, `web.homelab.local`) are not answered
by mDNS. Add them to the laptop hosts file, pointing at the box's LAN address.

## Day-to-day

**Change something:** edit the manifest, push to `main`, wait up to about 3 minutes.
`kubectl edit` on a managed object is reverted by Argo CD (`selfHeal`).

**Add an app:** put manifests in `workloads/<name>/`, add `apps/<name>.yaml` pointing at
that path, push. The root Application picks up the new file.

**Prove the loop:** change `replicas` in `workloads/demo-web/deployment.yaml`, push, then
watch `kubectl -n demo-web get deploy -w`.

**Upgrade k3s:** bump `K3S_VERSION` in `host/versions.env`, pull on the box,
`sudo ./host/02-install-k3s.sh`. One node, so the API is down for the restart.

**Upgrade Argo CD:** change the tag in `bootstrap/argocd/kustomization.yaml`, push.

**Rebuild drill:** `sudo ./host/99-uninstall.sh` (deletes the cluster and all PVC data on
the node), then the build order again. If something is missing afterwards, it was not in
this repo and needs to be added.

## Rules

- No hand edits on the box. Practice namespaces created by hand (`ckad-*`) are the
  exception; they are throwaway and not in Git.
- Nothing secret in this repo. There is no secret management yet; add Sealed Secrets
  before the first app that needs a credential in Git.
- Every workload sets `namespace`, resource requests and limits, and both probes.

## Status

Validated offline only (`bash -n`, `shellcheck`, `yamllint`, `kubectl kustomize`).
Not yet run on the real host. Resource limits for Argo CD are starting values, not
measurements.
