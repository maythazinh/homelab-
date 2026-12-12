# CLAUDE.md

Single-node k3s home lab managed by Argo CD. README.md has the architecture and the
build order; read it instead of re-deriving them.

This is a **public personal GitHub repo** (`maythazinh/homelab`). No secrets, kubeconfig,
node token, Tailscale address or employer names in anything committed. Commits use the
repo-local personal identity.

## Layout

- `host/` numbered bash scripts, run **on the box** with sudo. Not run from WSL.
- `bootstrap/argocd/` kustomization: pinned upstream Argo CD install plus patches.
- `bootstrap/root-app.yaml` app of apps; syncs `apps/`.
- `apps/<name>.yaml` one Argo CD Application per thing.
- `workloads/<name>/` the manifests an Application points at.
- `laptop/get-kubeconfig.sh` the only script meant for the laptop.

## Checks before committing

```bash
bash -n host/*.sh bootstrap/*.sh laptop/*.sh
shellcheck -x host/*.sh bootstrap/*.sh laptop/*.sh
yamllint .
kubectl kustomize bootstrap/argocd >/dev/null     # fetches the pinned upstream manifest
kubectl kustomize workloads/demo-web >/dev/null
```

## Gotchas

- Patches in `bootstrap/argocd/` must not set `metadata.namespace`: the upstream manifest
  has none, and patches are matched before the namespace transformer runs.
- Argo CD is applied with server-side apply (CRDs exceed the client-side annotation limit),
  both in `bootstrap/10-argocd.sh` and in `apps/argocd.yaml`.
- `apps/argocd.yaml` has `prune: false` on purpose so a bad commit cannot delete Argo CD.
- A push to `main` is a deploy. There is no staging.
