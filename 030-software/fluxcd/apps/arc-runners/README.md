# ARC Runners (`arc-runners`)

Ephemeral GitHub Actions runners managed by ARC (`gha-runner-scale-set`).

- Namespace: `arc-runners` (restricted Pod Security labels)
- Scale set name / `runs-on`: `bookmarks-runner`
- Target: `https://github.com/shokohsc/bookmarks`
- Autoscaling: `minRunners: 0`, `maxRunners: 1`
- No Docker-in-Docker; shell runner only (rootless BuildKit can be added as a separate scale set)

## Security

- `automountServiceAccountToken: false`
- Non-root, RuntimeDefault seccomp, all capabilities dropped
- No privileged/host access; ephemeral work volume (`emptyDir`)
- Cilium egress limited to DNS, in-cluster llama.cpp, and required external endpoints
- Runner namespace is not exempt from Gatekeeper/PSA restricted policy

## Secret (required before reconcile)

Create/replace `secret.yaml` with a PAT that can register runners:

- Fine-grained PAT: Administration **Read and write** on `shokohsc/bookmarks`
- Classic PAT: `repo` scope

Encrypt with SOPS (repo key) before committing:

```bash
sops -e -i 030-software/fluxcd/apps/arc-runners/secret.yaml
```

The key name must remain `github_token` (expected by `gha-runner-scale-set`).

## Notes

- `readOnlyRootFilesystem` is `false` for the runner container because the runner writes under its work/home paths; the work dir is an isolated `emptyDir`.
- For container image builds, prefer a separate rootless BuildKit runner scale set; do not enable DinD.
- Pin image/chart versions and update deliberately.
