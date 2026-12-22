# S3 on Unraid: next uses

Versity S3 Gateway runs on box and holds the Longhorn backups. See
`docs/superpowers/specs/2026-12-22-longhorn-backups-versity-design.md`.

- [ ] Decide which existing shares to expose as buckets, and which should be read-only
- [ ] Add an `S3` share as the bucket root if buckets should be created on demand
- [ ] Get alerts delivered: Alertmanager's only receiver is `null`, so `LonghornBackupStale` notifies nobody
