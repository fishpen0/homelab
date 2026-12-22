# Prometheus volume uses 59 GB of disk for a 20 GB volume

Checked 2026-12-22. Most of it is Longhorn snapshots, not metrics:

- `pre-kps92-prometheus-20261012`: 20.7 GB, taken by hand on 2026-10-13 before a chart upgrade
- `d7081344-c716-4d8a-9be2-37fffb475dd1`: 19.9 GB, already marked removed. It's the newest snapshot, directly under the live volume. Longhorn can't purge it there until a newer snapshot exists.

With replicas=2 the cost on disk is double.

- [ ] Delete the October snapshot if it's no longer needed as a rollback point
- [ ] Take a new snapshot so the removed one can be purged, delete it again, and check that the space comes back
- [ ] Same for the other leftovers: `pre-kps92-grafana-20261012`, `pre-kps94-grafana-20261209`, `pre-kps94-alertmanager-20261209`, `pre-forgejo-17-3-1`
