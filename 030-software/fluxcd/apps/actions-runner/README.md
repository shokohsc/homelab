# Self-hosted GitHub Actions runner (`actions-runner`)

Serves the self-hosted jobs in [`shokohsc/bookmarks`](https://github.com/shokohsc/bookmarks) that use `runs-on: [self-hosted, linux]`:

- `build-llm` in `.github/workflows/build.yml` — LLM-tagged GitHub Pages build.
- `build-and-push` in `.github/workflows/docker.yml` — builds the site, packages it as a `scratch` OCI image with `crane`, and pushes it to GHCR.

Both need the in-cluster llama.cpp service for tag generation.

## How it works

- The official runner image is used. An init container copies the runner binaries into a writable `emptyDir` mounted at `/runner`, fetches a **fresh registration token** from the GitHub API using a PAT, and configures the runner (`--replace`, `--ephemeral`, `--disableupdate`).
- The PAT is only present in the init container; the long-running runner process (and therefore Actions job steps) never inherits it.
- The main container runs `/runner/run.sh` with:
  - `LLM_BASE_URL=http://llamacpp.llamacpp.svc.cluster.local`
  - `LLM_MODEL=Qwen3.6-35B-A3B-131K`

  `llm-tagger.js` in the bookmarks repo posts to `${LLM_BASE_URL}/v1/chat/completions` (OpenAI-compatible) when `LLM_TAGGING: true` is set by the workflow. llama.cpp serves that API over in-cluster DNS — no external route or public exposure needed. `LLM_MODEL` must be a llama.cpp **preset name** from `apps/llamacpp/config/config.ini` (e.g. `Qwen3.6-35B-A3B-131K`), not the GGUF filename.
- The image build needs no Docker daemon: the workflow downloads a pinned `crane` binary and pushes the static site directly to GHCR, which keeps the job compatible with the pod's read-only root filesystem and non-root security context.
- Default runner labels `self-hosted`, `linux`, `x64` are added automatically by GitHub and are what the workflows match. Add custom labels by setting `RUNNER_LABELS` in `deployment.yaml`.

## One-time setup

1. Create a PAT with **Administration: Read and write** on `shokohsc/bookmarks` (fine-grained), or use a classic PAT with the `repo` scope. `Actions: write` is not sufficient — the runner registration-token API requires administration access.
2. Replace `CHANGE_ME` in `secret.yaml` with the PAT, then encrypt it:

   ```bash
   sops --pgp DCCB612CCF10CFA0670BD8E74DED0FFEA5AFCC03 -e -i secret.yaml
   ```

   Flux decrypts it via the `sops-gpg` secret in `flux-system`. Do not commit the plaintext token.
3. Commit and push. Flux reconciles the `apps` Kustomization and registers the runner.

## Notes

- Registration tokens expire after one hour; the init container requests a new one on every pod start, so no manual re-registration is needed.
- The runner is configured as **ephemeral** (`--ephemeral`) so each pod handles one job and exits cleanly; Kubernetes/Flux restarts it with a fresh registration. Automatic runner software updates are disabled (`--disableupdate`) because the image tag is the controlled update mechanism.
- The runner has no Kubernetes ServiceAccount token (`automountServiceAccountToken: false`) and is limited by `cilium-network-policy.yaml` to DNS, the `llamacpp` Service (port 80), and external traffic (GitHub, npm, GHCR, crane download).
- GitHub warns about self-hosted runners on public repos. The bookmarks workflows only run untrusted code (`pull_request`) on `ubuntu-latest`; the self-hosted jobs trigger only on pushes to `main` and manual dispatch. Keep it that way.
