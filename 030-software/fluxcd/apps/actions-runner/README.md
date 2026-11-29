# Self-hosted GitHub Actions runner (`actions-runner`)

Serves the `build-llm` job in [`shokohsc/bookmarks` `.github/workflows/build.yml`](https://github.com/shokohsc/bookmarks/blob/main/.github/workflows/build.yml), which uses `runs-on: [self-hosted, linux]`.

## How it works

- The official runner image is used. An init container copies the runner binaries into a writable `emptyDir`, fetches a **fresh registration token** from the GitHub API using a PAT, and configures the runner (`--replace`, so pod restarts re-register cleanly).
- The PAT is only present in the init container; the long-running runner process (and therefore Actions job steps) never inherits it.
- The main container runs the runner with:
  - `OLLAMA_BASE_URL=http://llamacpp.llamacpp.svc.cluster.local`
  - `OLLAMA_MODEL=Gemma-4-E4B-Uncensored-HauhauCS-Aggressive-Q8_K_P`

  `llm-tagger.js` in the bookmarks repo posts to `${OLLAMA_BASE_URL}/api/chat` when `LLM_TAGGING: true` is set by the workflow. llama.cpp's Ollama-compatible API is reached over in-cluster DNS — no external route or public exposure needed. Adjust `OLLAMA_MODEL` to match an alias/preset served by the `llamacpp` app (see `apps/llamacpp/config/config.ini` and its `--alias` argument).
- Default runner labels `self-hosted`, `linux`, `x64` are added automatically by GitHub and are what the workflow matches. Add custom labels by setting `RUNNER_LABELS` in `deployment.yaml`.

## One-time setup

1. Create a PAT with **Actions: write** on `shokohsc/bookmarks` (classic PATs need `repo`).
2. Replace `CHANGE_ME` in `secret.yaml` with the PAT, then encrypt it:

   ```bash
   sops --pgp DCCB612CCF10CFA0670BD8E74DED0FFEA5AFCC03 -e -i secret.yaml
   ```

   Flux decrypts it via the `sops-gpg` secret in `flux-system`. Do not commit the plaintext token.
3. Commit and push. Flux reconciles the `apps` Kustomization and registers the runner.

## Notes

- Registration tokens expire after one hour; the init container requests a new one on every pod start, so no manual re-registration is needed.
- The runner has no Kubernetes ServiceAccount token (`automountServiceAccountToken: false`) and is limited by `cilium-network-policy.yaml` to DNS, the `llamacpp` Service (port 80), and external traffic.
- GitHub warns about self-hosted runners on public repos. This workflow only triggers on pushes to `main` and manual dispatch (no `pull_request` trigger), so untrusted fork PRs cannot schedule jobs on it. Keep it that way.
