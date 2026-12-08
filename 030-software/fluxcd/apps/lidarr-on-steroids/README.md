# lidarr-on-steroids

[Lidarr](https://lidarr.audio) bundled with [Deemix](https://deemix.app) as an
indexer/download client, running **rootless** with a **read-only root
filesystem** (restricted Pod Security).

- Lidarr UI: https://lidarr-on-steroids.${domain}
- Deemix UI: https://deemix-on-steroids.${domain}

## Why a custom image?

The upstream `youegraillot/lidarr-on-steroids` image is built on the hotio
s6-overlay init, which runs as root and rewrites `/etc` and `/usr` at boot. That
cannot run with `runAsNonRoot`/`readOnlyRootFilesystem`.

The image used here replaces the root s6 init with a small non-root supervisor
that only writes to mounted volumes (`/config`, `/config_deemix`, `/downloads`,
`/music`) and `/tmp`. It also builds on the latest plugin-enabled Lidarr
(`ghcr.io/hotio/lidarr:pr-plugins`) and compiles deemix from its last upstream
commit.

Source changes live in the `lidarr-on-steroids` repo (branch
`nonroot-readonly`): rewritten `Dockerfile`, `root/usr/local/bin/entrypoint.sh`,
`root/usr/local/bin/autoconfig.sh`, plus a GHCR publish workflow. Build a
multi-arch image and push it to `ghcr.io/shokohsc/lidarr-on-steroids` once the
change is merged; then pin this Deployment by digest.

## Storage

| Mount | Source | Purpose |
| --- | --- | --- |
| `/config` | PVC `config` | Lidarr database, plugin, logs |
| `/config_deemix` | PVC `config-deemix` | Deemix settings and `login.json` (ARL) |
| `/downloads` | NFS `${nfsDownloadsServer}:/lidarr` | Deemix output / Lidarr import source |
| `/music` | NFS `genji:/music/tracks` | Lidarr library (shared with swingmusic/radio) |
| `/tmp` | `emptyDir` | Required because the root filesystem is read-only |

`fsGroup: 1000` makes the PVCs writable by the non-root user and the NFS
exports are group/other writable.

## First run

1. Open the Deemix UI and log in to Deezer.
2. `AUTOCONFIG` installs the Deemix plugin (restarting Lidarr in place), then
   configures the root folder, delay profile, indexer and download client from
   the ARL in `/config_deemix/login.json`.
3. Optionally set `FLAC2CUSTOM_ARGS` to enable import-time transcoding.
