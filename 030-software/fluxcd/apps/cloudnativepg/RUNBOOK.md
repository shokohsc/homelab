# CloudNativePG `main` runbook

## Backups

The `backup` CronJob in `cnpg-system` runs daily at 04:00 UTC and dumps the databases
listed in `BACKUP_DATABASES` (cronjob.yaml) of the `main` cluster (custom compressed
`pg_dump` format) to the genji NFS `/backups` export. Disposable databases (`blocky`,
`gatus`, `*-logs`) are excluded; edit the comma-separated `BACKUP_DATABASES` value to
select which databases are backed up. If unset, all non-template databases are dumped.

```
/backups/postgresql/<database>/<database>-<YYYYMMDDTHHMMSSZ>.dump
```

Dumps older than 7 days (`RETENTION_DAYS`) are pruned automatically per selected
database. Existing dumps of deselected databases are not pruned. To restore a database:

```sh
pg_restore --host=main-rw.cnpg-system.svc.cluster.local --username=postgres \
  --dbname=<database> --clean --if-exists --no-owner --no-acl \
  /backups/postgresql/<database>/<database>-<timestamp>.dump
```

## main-2 stuck NotReady (pg_rewind loop)

### Symptoms
- Pod is `Running` but `Ready=False` with readiness probe 500.
- Controller logs: `Cannot extract Pod status ... connect: no such file or directory` for the pod socket.
- Instance logs repeat:
  - `servers diverged at WAL location ... on timeline ...`
  - `pg_rewind: error: could not read file .../pg_wal/...: read 0 of 8192`
  - `pg_rewind: error: could not find previous WAL record ...`
  - `Reconciler error ... error executing pg_rewind: exit status 1`

### Cause
The replica diverged after failover and local WAL required by `pg_rewind` is missing/corrupted (zero/invalid segment). `pg_rewind` cannot complete, so Postgres never starts and CNPG retries forever.

### Fix (rebuild the replica)
Rebuild only the broken replica from the healthy primary. This deletes the replica data and lets CNPG re-clone via `pg_basebackup`.

```sh
# Confirm primary is healthy and identify broken replica
kubectl get pods -n cnpg-system -L role,cnpg.io/instanceRole

# Rebuild broken replica (example: main-2)
kubectl delete pod main-2 -n cnpg-system --wait=false
kubectl delete pvc main-2 -n cnpg-system --wait=false
# If present:
# kubectl delete pvc main-2-wal -n cnpg-system --wait=false

# Verify recovery
kubectl get pods -n cnpg-system -w
kubectl logs -n cnpg-system main-2 --tail=200
kubectl logs -n cnpg-system -l app.kubernetes.io/name=cloudnative-pg --tail=100
```

### Notes
- Do not delete primary PVC.
- `pg_stat_user_tables.n_live_tup` on a standby can be zero; verify with real row counts / LSN comparison.
- References: CNPG troubleshooting ("Replicas out of sync when no backup is configured"), CNPG failure modes (replica rebuild), pg_rewind requires readable WAL back to divergence.
