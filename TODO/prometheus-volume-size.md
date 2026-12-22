# Prometheus volume uses 59 GB of disk for a 20 GB volume

Checked 2026-12-22. Most of it is Longhorn snapshots, not metrics:

- `pre-kps92-prometheus-20261012`: 20.7 GB, taken by hand on 2026-10-13 before a chart upgrade
- `d7081344-c716-4d8a-9be2-37fffb475dd1`: 19.9 GB, already marked removed but not purged

With replicas=2 the cost on disk is double.

- [ ] Delete the October snapshot if it's no longer needed as a rollback point
- [ ] Check that the space comes back, and find out why the second one was never purged
- [ ] Check the other volumes for leftover `pre-*` snapshots
