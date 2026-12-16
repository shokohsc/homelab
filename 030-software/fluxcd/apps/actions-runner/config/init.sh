#!/usr/bin/env bash
set -euo pipefail

# The image ships runner files under /home/runner. The deployment mounts a
# writable emptyDir at /runner, so copy the image contents there before
# configuring; config.sh/run.sh write state next to themselves.
umask 022
cp -R /home/runner/. /runner/
cd /runner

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
  --work /runner/_work
  --unattended
  --replace
  --ephemeral
  --disableupdate
)
if [[ -n "${RUNNER_LABELS:-}" ]]; then
  args+=( --labels "$RUNNER_LABELS" )
fi

./config.sh "${args[@]}"
