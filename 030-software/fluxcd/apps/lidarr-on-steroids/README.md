# lidarr-on-steroids

[Lidarr](https://lidarr.audio) bundled with [Deemix](https://deemix.app) as an
indexer/download client, running **rootless** with a **read-only root
filesystem** (restricted Pod Security).

- Lidarr UI: https://lidarr-on-steroids.${domain}
- Deemix UI: https://deemix-on-steroids.${domain}

## Why a custom image?

The upstream `youegraillot/lidarr-on-steroids` image uses the hotio s6-overlay
init, which runs as root and rewrites `/etc` and `/usr` at boot, so it cannot
run with `runAsNonRoot`/`readOnlyRootFilesystem`.

This app expects a rootless build of the same project (branch
`nonroot-readonly`):

- the root s6 init is replaced by a small non-root supervisor
  (`entrypoint.sh`) that starts Lidarr and Deemix directly as UID 1000 and only
  writes to mounted volumes and `/tmp`;
- it is built on the latest plugin-enabled Lidarr
  (`ghcr.io/hotio/lidarr:pr-plugins`) and compiles deemix from the last
  upstream deemix-gui commit;
- a GitHub Actions workflow publishes multi-arch images to GHCR.

Publish `ghcr.io/shokohsc/lidarr-on-steroids` from that repo, then pin the
Deployment image by digest.

## Storage

| Mount | Source | Purpose |
| --- | --- | --- |
| `/config` | PVC `config` | Lidarr config/plugins (database is Postgres) |
| `/config_deemix` | PVC `config-deemix` | Deemix settings and `login.json` (ARL) |
| `/downloads` | NFS `${nfsDownloadsServer}:/lidarr` | Deemix output / Lidarr import source |
| `/music` | NFS `genji:/lidarr` | Lidarr library |
| `/tmp` | `emptyDir` | Writable scratch for a read-only root filesystem |

`fsGroup: 1000` keeps the PVCs writable by the non-root user.

## First run

1. Open the Deemix UI and log in to Deezer.
2. `AUTOCONFIG` installs the Deemix plugin (restarting Lidarr in place), then
   configures the root folder, delay profile, indexer and download client from
   the ARL in `/config_deemix/login.json`.
