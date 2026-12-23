# Longhorn backups to Unraid through Versity

**Why:** Longhorn volumes only had in-cluster replicas, so wiping the cluster lost them. This also gives box an S3 endpoint for later uses.

**Goal:** nightly off-cluster backups of the volumes worth keeping, proven by a restore. Not a goal: protecting against losing box itself.

## Approaches

- **Versity S3 gateway (chosen):** S3 over ordinary folders, so existing shares can become buckets later.
- **NFS:** simpler for Longhorn alone, but gives nothing else an S3 API.
- **Garage:** a fuller object store, but its files can't be browsed on the share.

## Box

- Native template `versitygw`, tag `latest` (upstream publishes only that and exact versions), running as `99:100`.
- Port 7070 serves S3, and the web UI at `/ui/`.
- `/mnt/user/Backup/longhorn` is mounted at `/buckets/longhorn`. Only that subfolder is visible to the container, not the rest of `Backup`.
- The bucket root and the user accounts live in `appdata/versitygw`.
- The `longhorn` key owns only its bucket and can't create others.
- 1Password: `versitygw-root-secret-key`, `longhorn-s3-secret-key`.

To expose another folder, add a Path mapping to `/buckets/<lowercase name>`, then run `versitygw admin change-bucket-owner`. That command writes to the folder, so do it before making a mapping read-only.

## Cluster

- Default backup target `s3://longhorn@us-east-1/`, with credentials from the `longhorn-backup-s3` ExternalSecret.
- `backup-nightly` runs at 03:30 and keeps 7.
- PVCs opt in by label: Forgejo, Grafana and Alertmanager. Loki, Tempo, Prometheus, Zot and Verdaccio are left out on purpose.
- Alertmanager's PVC comes from a StatefulSet template, which only labels new PVCs, so the existing one was labeled by hand.
- `LonghornBackupStale` fires when an opted-in volume has had no good backup for 36 hours.

## Tested 2026-12-22

Backed up Grafana's volume, restored it to a scratch volume, and compared it with live Grafana: SQLite integrity ok, 39 dashboards, 4 data sources and 1 user on both.
