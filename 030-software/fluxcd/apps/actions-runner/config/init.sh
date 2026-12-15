#!/usr/bin/env bash
set -euo pipefail

# The image mounts its runner files from a read-only layer. Copy them into the
# emptyDir shared with the main container so config.sh/run.sh can write state.
# cp -r /home/runner/ /runner/

repo="$GITHUB_REPOSITORY"
if [[ "$GITHUB_PAT" == "CHANGE_ME" || -z "$GITHUB_PAT" ]]; then
  echo "Set a real GITHUB_PAT in the SOPS-encrypted 'credentials' secret." >&2
  exit 1
fi

# Registration tokens expire after one hour, so fetch a fresh one on every
# start (also covers pod restarts re-registering with --replace).
# Managing self-hosted runners requires Administration:write on a fine-grained
# PAT (or the `repo` scope on a classic PAT); Actions:write is not enough.
if ! token="$(curl -fsS -X POST \
  -H 'Accept: application/vnd.github+json' \
  -H "Authorization: Bearer $GITHUB_PAT" \
  -H 'X-GitHub-Api-Version: 2022-11-28' \
  "https://api.github.com/repos/$repo/actions/runners/registration-token" \
  | jq -r '.token')"; then
  echo "Could not obtain a runner registration token for $repo." >&2
  echo "Ensure GITHUB_PAT has Administration:write (fine-grained) or repo scope (classic)." >&2
  exit 1
fi

if [[ -z "$token" || "$token" == "null" ]]; then
  echo "Could not obtain a runner registration token for $repo" >&2
  exit 1
fi

args=(
  --url "https://github.com/$repo"
  --token "$token"
  --name "$RUNNER_NAME"
  --work /home/runner/_work
  --unattended
  --replace
)
if [[ -n "${RUNNER_LABELS:-}" ]]; then
  args+=( --labels "$RUNNER_LABELS" )
fi

/home/runner/config.sh "${args[@]}"
