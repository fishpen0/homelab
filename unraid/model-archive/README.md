# Model archive catalog

The [collection](models.md) explains the shortlist. The [standalone worker](https://github.com/fishpen0/model-archive) owns the live catalog, locks and Python code. The worker repository is private. This directory contains the Unraid scripts, schedule and collection plan. Make catalog edits and run Python commands in the standalone repository. Box uses a locally loaded image with an embedded catalog.

## Browse the archive

Open [Model archive](http://box.ferret-pound.ts.net:8745/) over Tailscale. The private HTTP endpoint has no separate login. Anyone allowed to reach Box on TCP 8745 can read catalog metadata. Only following the pinned source links requires Hub access.

Search by model name, filename or commit. Open a selection for its source, revision, audit result, files and hashes. Check two rows and choose **Compare** for a file-by-file comparison. Bookmark a detail or comparison URL to revisit the same locks. Unmanaged means the archived lock is no longer enabled. Pending means there is no audit result for that lock yet. Local hashes are acquisition records.

The worker publishes a single self-contained `reports/web/index.html` on inventory, verify, sync and nightly maintenance. If generation fails, check the snapshot timestamp and rerun `bash /boot/config/plugins/model-archive/maintenance.sh inventory` on Box. This works offline and does not start queued transfers.

### Service installation and recovery

The [web helper](web.sh) runs the existing worker image with a separate Python entry point. It binds only Box's Tailscale IP and mounts just the generated directory read-only. Docker restarts the service unless stopped manually. Leave the root share, raw reports, credentials and Docker socket unmounted.

1. Load the tagged image and run offline inventory as described below. Check that `tailscale ip -4` matches the address in the helper.
2. For a new installation copy `web.sh` to `/boot/config/plugins/model-archive/` and run `bash /boot/config/plugins/model-archive/web.sh`. If an existing container is stopped, use `docker start model-archive-web`.
3. Check the timestamp in the browser. Ordinary catalog changes require no server restart. To update the server itself, review the image tag in both helpers and recreate only the web container, retaining the old image for rollback.

## Monitoring

Open [Model archive · Box](https://grafana.ferret-pound.ts.net/d/model-archive/model-archive) in Grafana. The dashboard links to the catalog and recent Loki errors. Report age is distinct from time since successful sync. Inventory refreshes report age without advancing sync success. The current stats hide values older than 36 hours and graphs retain historical samples. Headroom accounts for the queue, reserve, physical space and 16 MiB scratch. Unknown verification age means no successful audit was recorded.

The nightly worker uses `model-archive:0.4.0-3334a11`. The separate static server can remain on its Phase 6 image. The worker records `reports/summary.json` and `reports/metrics/model_archive.prom` locally. The [Alloy runbook](../alloy/README.md#model-archive-on-box) explains the volatile mirror, syslog bridge and troubleshooting. No monitoring service is required for archive operations. A read-only plan never updates telemetry.

Check [active alerts](https://prometheus.ferret-pound.ts.net/alerts) directly. Alertmanager currently has only a null receiver. For verification failures inspect the catalog and local reports, then run offline verification. For exhausted headroom review queued files and per-disk availability. For a missed sync check the scheduler and latest maintenance report before retrying. To refresh metrics without downloading anything, run `bash /boot/config/plugins/model-archive/maintenance.sh inventory`.

## Run locally

From the standalone repository root with Python 3.11+ (tested on 3.15):

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -c constraints.txt -r requirements.txt
.venv/bin/python archive.py check
.venv/bin/python -m unittest
```

The checks and tests run offline. The following preview contacts the Hub anonymously and prints a unified diff of file metadata and total byte change. It defaults to the upstream main branch. Review the proposed commit, then use its full SHA to avoid a moving target.

```sh
.venv/bin/python archive.py lock qwen35-9b-q6
.venv/bin/python archive.py lock qwen35-9b-q6 --revision 3885219b6810b007914f3a7950a8d1b469d598a5 --write
.venv/bin/python archive.py check
```

## Review a selection

1. Copy the [pilot YAML](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/catalog/qwen35-9b-q6.yaml) to a unique lowercase ID matching its filename. Start disabled. List exact relative paths, including the model card, license notices, required configs, processors and all shards. Use separate IDs for variants. The checker recognizes numbered `-00001-of-00002` sets. Review model-specific dependencies and index files manually.
2. Set optional `parent` to the upstream repo and `parent_revision` only when the actual source commit is documented. If the card refers to the parent's LICENSE, use `license_revision` to pin its snapshot. The pilot's conversion card links to Qwen's Apache 2.0 license. Its conversion input commit is unknown.
3. Preview and write the reviewed [lock](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/locks/qwen35-9b-q6.json). The Hub supplies paths, sizes, LFS SHA-256 or Git blob SHA-1 and license metadata at the resolved commit. The optional parent notice is a separate file under `license.file`, included in the byte total. Sync stores it as `notices/LICENSE`.
4. Inspect the diff and run `check`. The selection digest covers all YAML fields except `enabled` and `retention`, serialized with Python's `json.dumps(selection, sort_keys=True, separators=(",", ":"), ensure_ascii=True)` and hashed as UTF-8 with SHA-256. Offline checks detect malformed records and stale selections. They cannot authenticate upstream metadata or verify downloaded content.
5. Keep new entries disabled until their planned acquisition. Review the lock with any activation change. Both `permanent` and `replaceable` are review labels. Removing or disabling a selection leaves archived revisions intact. Never overwrite a published receipt when refreshing a Git lock.

## Prepare Unraid storage on box

1. Start the array. In **Shares → Add Share**, create `Models` with **Array** primary storage, **None** secondary storage, **High-water** allocation and automatic splitting of any directory. Leave all eligible data disks available. On older versions set **Use cache pool** to **No**. Disable both SMB and NFS exports.
2. Set **Minimum free space** to **20 GB** for the 7.46 GB pilot. Confirm at least one eligible disk has more than 20 GB free. Raise the setting above the largest individual file before larger batches. [Unraid share settings](https://docs.unraid.net/unraid-os/using-unraid-to/manage-storage/shares/) govern placement when creating a file. Aggregate free space cannot guarantee a particular disk has room to finish a resumed file.
3. In the Unraid Web Terminal, run this once after creating the share. It checks the mount and path, refuses to overwrite an existing marker and reports available space. If it fails, inspect the share before continuing.

```sh
(
  set -euC
  mountpoint -q /mnt/user
  cd /mnt/user/Models
  printf '%s\n' homelab-model-archive-v1 > .model-archive
  cat .model-archive
  df -h .
)
```

The marker identifies the intended archive root. Leave it in place. Keep the public pilot anonymous. No Hub token, scheduler, container or host Python install is needed for this setup.

### Worker preflight

In the worker container, bind the share root directly at `/archive`. The read-only check below models the entire pilot plus an illustrative 1 GB of transient data. It also works for disabled selections.

```sh
python archive.py preflight qwen35-9b-q6 --root /archive --temporary-bytes 1000000000
```

The 2 TB budget is an application limit with 150 GB reserved, leaving 1.85 TB for peak usage. The check counts every regular file under the root, including staging, hidden and unmanaged files. It rejects links and special files. Sync repeats this check under the writer lock before each transfer. It reserves 16 MiB for metadata and streams directly to the array. Recheck the host array mount before launching the container. A successful check cannot reserve physical disk space.

## One-shot worker

Use [maintenance.sh](maintenance.sh) on Box. Its default command is **maintain**, which runs sync, rotates verification and checks upstream under a single lock. The [cron entry](model-archive.cron) runs at 04:37 Box local time. The script requires the array mount and a preloaded image, with pulling disabled. A failed job logs to syslog under `model-archive`.

```sh
cd /boot/config/plugins/model-archive
bash maintenance.sh plan
bash maintenance.sh maintain
bash maintenance.sh verify
cat /mnt/user/Models/reports/status.json
```

Maintenance checks one completed selection per night, including historical revisions, starting with the least recently attempted. A failed hash stays visible until a successful recheck in rotation. The separate full offline audit writes its own report. Enabled repositories are checked anonymously at first sight and every seven UTC calendar days. Changed heads are informational. Gating or denied/missing responses need review. Transient errors retry next night. No lock is advanced.

Check the timestamp as well as errors in `reports/status.json`. If a mount, lock or report write fails, the prior report may remain. Each finished maintenance run also records a dated JSON snapshot under `reports/runs/`. Pending bytes measure remaining transfers. Budget values include staging and retained revisions and are sampled before the report write.

### Apply a reviewed snapshot between runs

1. In the standalone repo review each selection and lock diff, run tests, commit and check [Buildkite](https://buildkite.com/fishpen0/model-archive). Build from a clean checkout and transfer the tagged image directly. No registry login is needed.

```sh
set -euo pipefail
test -z "$(git status --porcelain)"
image=model-archive:0.4.0-$(git rev-parse --short HEAD)
docker build --platform linux/amd64 --build-arg SOURCE=https://github.com/fishpen0/model-archive --build-arg REVISION="$(git rev-parse HEAD)" -t "$image" .
docker save "$image" | gzip -1 | ssh root@box.ferret-pound.ts.net docker load
```

2. Update the image in the homelab helper. Copy it to `/boot/config/plugins/model-archive/maintenance.sh.new` on Box. Confirm no job is active, run `bash maintenance.sh.new plan` from that directory and review incoming bytes, unmanaged revisions, largest file and capacity. Rename the candidate to `maintenance.sh` on the same filesystem. Keep the previous image tag for rollback. Reverting the script leaves acquired data intact.
3. For initial installation only, copy the cron file to `/boot/config/plugins/dynamix/model-archive.cron` and run `update_cron`. Confirm the line with `grep model-archive /etc/cron.d/root`. To pause, rename the cron file with a .disabled suffix and rerun `update_cron`. This leaves any active job running. After a Docker data reset reload the pinned image before resuming.

### Worker commands

- **plan** validates all selections, including disabled ones. It reports enabled missing items, remaining payload bytes, retained historical or unmanaged revisions and capacity errors. It makes no archive changes. A missing selection can have zero remaining bytes if publication was interrupted.
- **sync** takes a nonblocking advisory lock on the existing marker, repeats the plan, and downloads sequentially. A stopped process releases the lock. Never replace the marker while a job is running. The pinned Hub client's `hf_hub_download` discards interrupted temporary files, so the worker uses its seekable `HfFileSystem` interface instead. It resumes at the staged byte count in 8 MiB reads. Public models only.
- **verify** re-reads every completed payload, including unmanaged revisions. It checks size, Hub LFS SHA-256 or Git blob SHA-1, and local SHA-256. Each audit writes a separate JSON record under `reports/runs/`. A mismatch returns nonzero. Never treat a successful inventory as a full hash audit.
- **inventory** rebuilds `reports/inventory.json` and `reports/inventory.csv` from completed receipts with size checks. Sync refreshes these indexes after success. Keep the previous indexes if a receipt fails validation. For offline recovery, run inventory or verify with only the archive mount and tmpfs, omitting both configuration mounts.

### Publication and recovery

Each selection uses the SHA-256 of its normalized lock JSON as a directory key. Partial files stay under `.staging/<id>/<key>/`. After validating every file, sync writes the selection, lock, checksums and manifest, then renames the directory into `archive/<repository>/<commit>/<id>/<key>/` and writes `COMPLETE` last. A retry after a crash between rename and completion rechecks the existing bytes. Keep staging and archive on the same share. Confirm directory rename behavior on the actual array in Phase 4.

A failed download retains partial bytes. Retry the same pinned selection. On a digest mismatch, inspect the reported path and lock first. A full-size corrupt staging file will keep failing until an operator moves it aside for review. Published data is never repaired or pruned automatically. Restore damaged published files from an independent verified backup. Local hashes detect corruption but are not tamper-proof signatures.

## Phase 4 pilot

These steps document the original pilot on a fresh archive. For the live archive, use the maintenance helper above.

Use [pilot.sh](pilot.sh) with the locally loaded `model-archive:0.1.0-d320e2e` image on Box. No GHCR login is needed. Override `MODEL_ARCHIVE_IMAGE` for another preloaded tag. No appdata configuration or scheduled jobs are needed.

1. Confirm the share settings above and Docker is running. From the directory containing the script, run `bash pilot.sh setup`. This inspects the local image and runs the offline catalog check and plan. Expect one missing selection, 7,458,391,584 incoming bytes and no errors on a fresh archive.
2. Run `bash pilot.sh sync`. From a second Web Terminal in the same directory, check `bash pilot.sh progress` and run `bash pilot.sh stop` once staging has grown by a few hundred MB. The first command will exit early. Wait for the container to exit.
3. Run `bash pilot.sh plan`. The remaining byte count should have dropped. Run `bash pilot.sh sync` again to finish. If the download already completed, do not delete the archive to repeat the test.
4. Run `bash pilot.sh plan` (expect zero incoming), repeat `bash pilot.sh sync` and then run `bash pilot.sh verify` and `bash pilot.sh inventory`. Expect one completed selection and no errors. Inspect `/mnt/user/Models/reports/`. Leave corruption and restore tests for a disposable copy.
