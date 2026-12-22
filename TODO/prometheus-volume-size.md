# Leftover Longhorn snapshots

Prometheus's 20 GB volume was using 59 GB because of two old snapshots. Both were cleared 2026-12-22.

Longhorn can't purge the snapshot directly under the live volume, so a volume that has ever had one keeps up to a second copy of its data. For Prometheus that means usage can climb back to about 40 GB, but not 59.

- [ ] Delete the other pre-upgrade snapshots once they're not needed: `pre-kps92-grafana-20261012`, `pre-kps94-grafana-20261209`, `pre-kps94-alertmanager-20261209`, `pre-forgejo-17-3-1` (about 0.7 GB in total)
- [ ] Delete `pre-*` snapshots as part of finishing an upgrade
