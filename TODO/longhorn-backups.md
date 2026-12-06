# Longhorn Backups

Configure an external backup target so Longhorn volumes survive intentional node wipes (beyond the existing 2-replica in-cluster redundancy).

Two options available on the NAS host:
- **NFS** — already available; Longhorn supports NFS backup targets natively
- **S3-compatible** — set up Garage on the NAS host (not MinIO — see notes); Longhorn supports S3-compatible targets

Either works. S3 gives better flexibility (can also be used by other tools). NFS is simpler to stand up.

Steps:
1. Choose NFS or S3-compatible (Garage on NAS)
2. If S3: deploy Garage on NAS (Docker container), create a bucket + access credentials
3. Configure Longhorn `backupTarget` and `backupTargetCredentialSecret` in the HelmRelease
4. Set a recurring backup schedule (RecurringJob) — e.g. daily snapshot + weekly backup
