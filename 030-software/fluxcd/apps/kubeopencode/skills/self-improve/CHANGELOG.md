## 2026-12-29

- learned-rules: validate backup database allowlists against the live catalog and include app-created data databases.
  - What: the CNPG backup CronJob moved from dumping every non-template database to an explicit `BACKUP_DATABASES` allowlist; *arr apps create their own `*-main` and `*-logs` databases outside the declarative `Database` resources, so the allowlist must include `*-main` while skipping `*-logs`, `blocky`, and `gatus`.
  - Why: deriving the selection only from Git's `Database` manifests would silently drop live application state, while trusting an unvalidated allowlist would dump or fail on non-existent or unsafe names.
  - Benefit: backups cover every data-bearing database, avoid disposable logs, and surface typos as warnings without failing the whole job.

## 2026-12-26

- learned-rules: back up CNPG databases to NFS with a `pg_dump` CronJob instead of native barman object-store backups.
  - What: a task required CloudNativePG backups for every database on the genji NFS server; CNPG `Backup`/`ScheduledBackup` only write to S3/Azure/GCS or CSI volume snapshots, so the solution discovers non-template databases via `pg_database`, dumps each to `/backups/postgresql/<db>/` on `genji.${domain}` NFS, and reads the existing SOPS `postgres` secret via `secretKeyRef`.
  - Why: pointing CNPG at an NFS export is impossible without an S3 gateway, and creating 26 new SOPS secrets would be unmaintainable when the superuser secret is already present.
  - Benefit: per-database backups land directly on NFS with zero new secrets and automatically cover databases added later.

## 2026-12-17

- learned-rules: render both charts when one chart references another chart's generated service account.
  - What: the ARC runner scale set's `controllerServiceAccount.name` pointed at a stale name, so its RoleBinding granted secret access to a non-existent account and the controller got `secrets "github-auth" is forbidden`.
  - Why: Helm does not validate RoleBinding subjects, so the wrong service account name renders cleanly and only fails at runtime.
  - Benefit: the controller can read the runner auth secret, and future cross-namespace RBAC wiring is checked before deployment.

## 2026-12-16

- learned-rules: seed non-root writable mounts with a plain recursive copy.
  - What: the actions-runner init container failed with `cp: preserving times for '/runner/.': Operation not permitted` while copying image files into an emptyDir.
  - Why: `cp -a` preserves ownership and timestamps on the destination directory root, which the non-root pod user does not own.
  - Benefit: runner pods register without metadata-preservation errors on strict security contexts.

## 2026-12-09

- learned-rules: point local-inference clients at the API the server actually implements.
  - What: the bookmarks tagger called Ollama's `/api/chat`, which llama.cpp answers with 404, and used the GGUF filename as the model id instead of the preset name.
  - Why: "Ollama-compatible" was assumed from an OpenAI-compatible server; every request silently fell back to basic tagging.
  - Benefit: local llama.cpp servers are used for real, and the model-id format is documented up front.
- learned-rules: publish static files as an OCI image without a container daemon.
  - What: the in-cluster runner has no Docker and a read-only root, so the image is built with `crane append --oci-empty-base` plus `crane mutate --set-platform`.
  - Why: an empty crane base leaves `os`/`architecture` blank, which breaks image-volume/containerd usage.
  - Benefit: static-site images can be produced from an unprivileged runner pod without DinD or Kaniko.
- learned-rules: runner registration tokens need repository administration permission.
  - What: the actions-runner init container got `curl: (22) ... 403` because the PAT only had Actions:write.
  - Why: `POST /repos/{owner}/{repo}/actions/runners/registration-token` requires Administration:write, not Actions:write.
  - Benefit: new runners register on first start instead of crash-looping on a documentation-only permissions mistake.
## 2026-12-08

- learned-rules: refined the entrypoint/read-only rule and added a stale-checkout rule.
  - What: lidarr-on-steroids' hotio s6 init rewrites `/etc` as root, so the rootless rebuild replaced the s6 entrypoint with a non-root supervisor and the app moved to restricted PSS with `readOnlyRootFilesystem`; the first attempt also duplicated an app already merged on `origin/main` because the checkout was behind.
  - Why: replacing the root init is the better fix when the image is ours, whereas a writable root is only a fallback for images we cannot rebuild; and branching from `origin/main` avoids duplicate PRs.
  - Benefit: rebuildable images get read-only roots without gatekeeper exemptions, and app work extends what is already on `main`.

## 2026-12-07

- learned-rules: file capabilities and no_new_privs are mutually exclusive.
  - What: quakejs runs as UID 1000 and binds :80 through a file capability in the image, so `allowPrivilegeEscalation: false` (no_new_privs) would silently drop the capability; the pod keeps it enabled with a gatekeeper ignore.
  - Why: adding `NET_BIND_SERVICE` to the bounding set is not enough when no_new_privs blocks file-capability elevation.
  - Benefit: non-root images that bind low ports get a working security context instead of a crash-looping Apache.
- learned-rules: entrypoint write paths decide whether readOnlyRootFilesystem is viable.
  - What: quakejs rewrites `/var/www/html` and `/quakejs/base` on every start, so the root filesystem stays writable with an explicit gatekeeper ignore rather than mounting emptyDirs over seeded content.
  - Benefit: app additions account for startup mutations of bundled files before forcing a read-only root.

## 2026-10-15

## 2026-10-13
- learned-rules: added 3 rules from the Loki single-binary -> distributed / RustFS migration (object-store buckets need provisioning; SOPS MAC spans unencrypted fields; zero unused Helm component replicas).
- why: these were objective pitfalls hit during the migration, each cost real debugging or blocked a non-destructive change.
- benefit: future object-storage migrations and secret handling avoid the same dead ends.
- learned-rules.md: added rule on handling secrets when the encryption key is unavailable.
  - What: placeholder secret manifests + the exact encrypt command instead of plaintext or stalling.
  - Why: a task required adding sops-encrypted secrets but the agent had no key and the repo was public.
  - Benefit: public repos stay leak-free and the change is still deliverable, with a clear hand-off.
## 2026-10-16

- learned-rules: OSS Loki and VictoriaMetrics only support time-based retention (no size cap); set retention to 1 week and size the PVC to fit.
## 2026-10-18

- learned-rules: `gh pr create` in CI containers needs explicit `--head`/`--base` even after a successful `git push -u`.
- learned-rules: always run `tofu validate` with the pinned provider after writing Terraform.
  - What: provider schemas enforce value enums that fmt/review miss (routeros `add_default_route` = "yes"/"no").
  - Why: a dual-WAN mikrotik change passed fmt but `tofu validate` rejected `add_default_route = "false"`.
  - Benefit: schema-level mistakes surface in seconds locally instead of at plan/apply time.
## 2026-10-19

- learned-rules: a GitHub PAT without the `workflow` scope cannot push changes under `.github/workflows/`.
  - What: put build-time config (e.g. `VITE_API_BASE`) in the Dockerfile/build step instead of a CI workflow edit.
  - Why: the push was rejected until the workflow change was reverted.
  - Benefit: deploy-time config lands without needing an elevated token scope or stalling on a rejected push.
## 2026-10-20

- learned-rules: event-driven config scripts never fire for state that already exists at apply time.
  - What: a mikrotik dhcp-client `script` was meant to rewrite a probe route's gateway, but the lease was already bound so the script never ran; the distance-1 default stayed "active" by recursively resolving its probe through the mobile WAN's default, silently egressing all VLAN traffic via mobile.
  - Why: lease-event scripts only trigger on subsequent lease changes, and recursive check-gateway resolution hides the failure behind an "active" route flag.
  - Benefit: prefer native declarative options (DHCP-installed default with distance) over event scripts, and verify actual egress per VLAN instead of trusting route status or pings to fixed IPs.

## 2026-10-23

- learned-rules: check an upstream image's ENTRYPOINT before adding an app.
  - What: YAMLResume publishes a CLI-only image; a plain Deployment/Service would never listen on HTTP, so the app uses a small Node wrapper around `yamlresume build`.
  - Why: the repo link alone does not imply a web server, and probes would fail only after rollout.
  - Benefit: app additions match the upstream interface instead of shipping a crash-looping manifest.
- learned-rules: soft deletes on config tables break unique constraints on re-add.
  - What: a GORM `DeletedAt` library-path row kept its (category, path) unique key, so deleting and re-adding the same path failed.
  - Why: soft delete hides the row from queries but not from the unique index.
  - Benefit: config tables use hard deletes, so remove/re-add works and duplicate checks stay simple.

## 2026-10-28

- learned-rules: derive egress policy dependencies from real workload config, including init containers and lifecycle hooks.
  - What: `shell2http` needed world egress only because its init container runs `apk add`; several config references pointed at namespaces that no longer exist.
  - Why: app-name-based guesses miss bootstrap downloads and keep stale dependencies alive.
  - Benefit: network policies stay least-privilege without breaking startup or preserving dead links.

## 2026-10-29

- learned-rules: never combine `failurePolicy: Fail` with an unscoped selector on a MutatingWebhookConfiguration.
  - What: `vpn-egress-webhook` matched every pod and used `Fail`, so an unready webhook denied all pod creation instead of only VPN-egress pods.
  - Why: `Fail` applies to every object the webhook matches, and an empty selector matches everything.
  - Benefit: `Ignore` plus an `objectSelector` keeps unrelated workloads creatable while the webhook is down or restarting.

## 2026-11-04

- learned-rules: apps gated by a one-time launch token need a documented token-retrieval step or a stable secret.
  - What: DeepSeek Harness prints its launch URL with a process token to the logs; the gateway URL alone returns 401 until that token is exchanged for a session cookie.
  - Why: exposing only the dashboard URL leaves users with an unusable app and no obvious next step.
  - Benefit: PRs for token-gated apps include the exact command to fetch the URL, so first access works without guesswork.

## 2026-11-15

- learned-rules: apps that generate signing keys on first start must persist them on a volume.
  - What: fastapi-dls generates NLS CA/SI keys into `CERT_PATH` on startup and signs client-tokens/leases with them; a fresh empty volume would silently regenerate them and break every licensed guest with `JWTError: Signature verification failed`.
  - Why: state produced by an app's startup is easy to treat as disposable when it is actually the trust anchor for all issued artifacts.
  - Benefit: app additions check whether generated material is a trust anchor before deciding which volumes are optional.
- learned-rules: when a gateway terminates TLS, override container commands that hardcode TLS keyfiles to plain HTTP.
  - What: the fastapi-dls image CMD requires `webserver.key`/`webserver.crt` for uvicorn; overriding `command` to plain HTTP behind the cilium gateway removed the need to provision any webserver certificate while guests still reach the service over HTTPS.
  - Why: upstream reverse-proxy examples show TLS termination at the proxy is the supported pattern, and the client-token env vars (`DLS_URL`/`DLS_PORT`) describe the external endpoint, not the container's.
  - Benefit: TLS-in-TLS double termination and self-signed cert babysitting are avoided for gateway-fronted apps.

## 2026-11-24

- learned-rules: verify every selector in copied workload blocks matches the workload's own labels.
  - What: the neko Deployment's podAntiAffinity and topologySpreadConstraints still selected `app: llamacpp`; the ConfigMap volume also had a `defaultMore` typo instead of `defaultMode`.
  - Why: these fields render fine and the pod schedules, so review-by-eye misses that affinity/spread and volume defaults are wrong.
  - Benefit: comparing manifests against docs catches silent copy-paste residue before it affects placement or permissions.
- learned-rules: explicitly enable AI features that default on only for the default provider.
  - What: Karakeep's `EMBEDDING_ENABLE_AUTO_INDEXING` defaults to false when `OLLAMA_BASE_URL` is set, and `EMBEDDING_DIMENSIONS` stayed at 1536 for a 768-dimension model, so semantic search was off.
  - Why: provider-specific defaults are easy to miss when only the model name and base URL are configured.
  - Benefit: self-hosted inference setups get working semantic features instead of silently disabled ones.

## 2026-12-16

- learned-rules: actions-runner init crashed because config.sh was run from the image path instead of the writable mounted workdir.
  - What: copy runner files into the mounted emptyDir and execute config/run from that same mount in both containers.
  - Why: read-only pod layouts with split mounts make the image's default runner path unwritable or missing from the running container.
  - Benefit: self-hosted runner pods register and start reliably under strict security contexts.
