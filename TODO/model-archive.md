# Model archive on Unraid

Preserve selected open-weight models as ordinary files on Unraid. Git records what to acquire. A one-shot Python worker on `box` uses the official [`huggingface_hub` library](https://huggingface.co/docs/huggingface_hub/en/guides/download) to download pinned artifacts directly to local storage.

The pilot covers acquisition, offline verification and recovery of a public GGUF. Add a searchable web catalog for individual artifacts and a Grafana dashboard for archive health. Keep model files local to Unraid. Distribution and inference remain out of scope.

## 1. Define the catalog and lock format

See the [34 model selections and rationale](../unraid/model-archive/models.md) for priorities, variants and budget. The inventory is a shortlist. Review the exact files before enabling each artifact.

- [x] Establish one YAML selection and matching JSON lock per artifact ID. See the [catalog workflow and schema](../unraid/model-archive/README.md).
- [x] Seed the [Qwen pilot](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/catalog/qwen35-9b-q6.yaml). The [reviewed lock](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/locks/qwen35-9b-q6.json) covers the Q6_K GGUF, README and parent license notice (7,458,391,584 bytes total).
- [x] Review the conversion card and pin its linked Apache 2.0 notice separately. The actual conversion input revision is unknown.
- [x] Implement metadata-only `lock` with commit resolution, file and byte diffs, selection digest and explicit writes.
- [x] Implement offline `check` and [tests](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/test_archive.py) for IDs, paths, shard sets, multiple variants, upstream metadata and stale locks.
- [x] Document retention labels and immutable revision policy. Activation is a separate manual step.

## 2. Prepare local storage on Unraid

- [x] Confirm the live mount, marker and pilot capacity on `box`. The Web Terminal showed `/mnt/user` mounted on `shfs`, the expected `homelab-model-archive-v1` marker under `/mnt/user/Models` and 30 TiB available. All ten data disks had at least 904 GiB free at setup.
- [x] Checked the live share config before acquisition. Array-only, high-water, unrestricted disk selection, default splitting, SMB/NFS exports off. The existing minimum free space setting (`shareFloor=781193962`) exceeds the proposed 20 GB pilot floor and was left unchanged.
- [x] Add a [read-only storage preflight](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/storage.py) and tests for mount identity, marker, all archive bytes, temporary space, physical free space and a 150 GB reserve inside the 2 TB budget.
- [x] Use anonymous Hub metadata access for the public pilot. Defer gated models until a read-only token can be supplied from a protected local file.

## 3. Implement the thin wrapper

See the [worker runbook](../unraid/model-archive/README.md#one-shot-worker). Tested the amd64 container locally with a disposable README and parent license selection, including a partial-file retry and offline verification. See Phase 4 for the live Unraid pilot results.

- [x] Package the worker as a one-shot Linux amd64 container for `box` with pinned dependencies. Document the build, configuration and manual commands in `unraid/model-archive/README.md`. Mount the reviewed catalog and locks read-only and the archive read-write. No database or persistent service required.
- [x] Implement `plan` to validate the mounted catalog snapshot, compare it with completed manifests and report missing, unmanaged and over-budget selections without writing files. Use the same checks inside `sync`. Run the storage preflight on the live mount before each transfer under the writer lock, including scratch/cache growth.
- [x] Serialize runs with an exclusive local lock and test recovery after a crash. Download one file at a time using pinned `HfFileSystem` range reads into staging. Keep partial files on the array for retries. Bound auxiliary caches and keep bulk data out of the container layer and Unraid boot device.
- [x] Re-read staged files. Check sizes and upstream digests where available, distinguishing LFS SHA-256 from Git blob IDs. Generate local SHA-256 for every file. Record the upstream verification method separately from the local SHA-256. Require an upstream digest for every file. On failure, preserve the last good revision, report the mismatch and require review before repair.
- [x] Publish validated files to a new revision directory without overwriting prior receipts. Preserve ordinary files independent of Hub cache symlinks. Write `COMPLETE` last. Ignore incomplete directories when indexing and test recovery after interrupted publication.
- [x] Implement offline `verify` and `inventory` commands. Rebuild JSON and CSV reports from completed manifests alone. Record source, revision, license, file hashes, byte counts, acquisition time and worker version. Store subsequent audit results separately from the immutable receipts.

```text
Models/
  .staging/<id>/<lock-digest>/
  archive/<owner>/<repo>/<commit>/<id>/<lock-digest>/
    files/                  # original relative paths
    notices/LICENSE         # when separately pinned
    selection.yaml
    lock.json
    manifest.json
    SHA256SUMS
    COMPLETE
  reports/
    web/                    # generated catalog and sanitized metadata only
    runs/                   # local audit and sync history
```

## 4. Validate the pilot and recovery

- [x] Enable only the pinned Qwen selection and dry-run the amd64 worker against a disposable local archive. Expected incoming size is 7,458,391,584 bytes. Package the image, catalog, locks, checksums and [pilot helper](../unraid/model-archive/pilot.sh).
- [x] Ran the [pilot procedure](../unraid/model-archive/README.md#phase-4-pilot) on Box with locally loaded image `model-archive:0.1.0-d320e2e`. Stopping mid-transfer left 503,316,480 bytes. The new plan called for 6,955,075,104 more bytes. The same staged file grew after restart. Docker briefly retained the container name after stop, so the helper now waits for cleanup.
- [x] Confirmed the live writer rejected a competing plan. In an isolated offline tmpfs container on Box, verified missing marker and budget refusal, coexistence of two revisions, retention after catalog removal and detection of same-size corruption. No production artifacts were modified by these failure tests.
- [x] Replanned with zero incoming bytes and repeated sync without networking. Fresh network-disabled containers rebuilt the inventory and verified all three files at 2026-12-30 00:32 UTC. GGUF SHA-256 matched the pinned [lock](https://github.com/fishpen0/model-archive/blob/580679cffc69a74ac18531552e70625328df055b/locks/qwen35-9b-q6.json).
- [ ] Restore a selection from an independent backup to a scratch directory and verify the restored checksums. Prioritize irreplaceable checkpoints and adapters for backup.

## 5. Schedule local maintenance and expand

- [x] Registered [nightly maintenance](../unraid/model-archive/README.md#apply-a-reviewed-snapshot-between-runs) at 04:37 Box local time in Unraid's active and persistent cron configuration. The [worker](https://github.com/fishpen0/model-archive/commit/f1c7eca) holds one lock through sync, rotating verification and weekly anonymous upstream checks. Reviewed locks only change through Git. The Phase 5 image was `model-archive:0.2.0-f1c7eca`. [Buildkite passed](https://buildkite.com/fishpen0/model-archive/builds/3).
- [x] Maintenance writes `reports/status.json` and dated run reports with last success, pending bytes, capacity, per-revision audit results, oldest verification and upstream status. Acquisition and audit failures return nonzero. On Box, three manual runs rotated through all three selections with unchanged upstream timestamps and no repeat transfers.
- [x] Added Qwen3 Embedding and Reranker 0.6B (2,414,977,385 bytes). All three selections passed offline verification at 2026-12-30 01:38 UTC. Archive usage including reports was 9,873,397,317 bytes.
- [x] Queued Gemma 4 12B IT Q4_0 with Q8_0 projector and the historical Qwen2.5 Coder 7B Instruct four-shard checkpoint for Batch 2. Box planned 22,621,908,290 incoming bytes with 1,817,487,917,177 bytes of headroom after peak and reserve. The 510 GB flagship stays excluded pending explicit review.
- [x] Batch 2 finished with five published selections, zero pending bytes and no errors. The full offline audit passed on 2026-12-30 at 03:16 UTC. Box confirmed 1,789,631,814,505 bytes of headroom after the planned Batch 3 peak and started Dolphin first.
- [x] Pin [Batch 3](https://github.com/fishpen0/model-archive/blob/87c7502bb9fad7d431acb82a3faaad348e5bba6c/batch-3.md) to worker `0.4.0-87c7502`. The reviewed queue adds 65 files totaling 27,856,053,551 bytes for Dolphin, GPT-OSS, PaddleOCR, Qwen Coder base, Qwen TTS and Whisper. [Buildkite passed](https://buildkite.com/fishpen0/model-archive/builds/7).
- [x] Batch 3 completed with eleven selections and 60,351,330,810 payload bytes. Box confirmed the 4A queue and available headroom before switching images.

### Batch 4

- [x] Stage [4A](https://github.com/fishpen0/model-archive/blob/3334a11492a1e75c5e0f8154e632bd0ec65625fc/batch-4.md) with [Buildkite #8](https://buildkite.com/fishpen0/model-archive/builds/8). After Batch 3 succeeds, check that only FLUX.2 Klein 4B, SDXL Base 1.0 and Wan 2.1 T2V 1.3B are queued. They add 40,488,516,278 bytes in 50 files. The 4A image disables the two 4B entries.
- [x] Box completed the 4A offline audit on 2026-12-30 at 04:15 UTC with 14 verified selections totaling 100,839,847,088 bytes, zero pending bytes and zero failures.
- [x] After verification, [activate 4B](https://github.com/fishpen0/model-archive/commit/a353e9a121f881adda03492499339f879ac174f3) for Gemma 4 12B IT and Qwen3.5 9B. [Buildkite #9](https://buildkite.com/fishpen0/model-archive/builds/9) passed. The live plan matched 43,281,158,175 bytes in 25 files. Box started the first download on 2026-12-30 at 04:17 UTC.
- [x] Batch 4B passed the full offline audit at 04:56 UTC on 30 December 2026. All 16 selections totaling 144,121,005,263 bytes verified successfully.

### Batch 5

- [x] Deploy [5A](https://github.com/fishpen0/model-archive/blob/052160f35dbf4d5cd5e51c2072d8b380e4f6bf9b/batch-5.md) after [Buildkite #10](https://buildkite.com/fishpen0/model-archive/builds/10). The live plan included Gemma 4 E2B IT, Qwen3.5 9B Heretic Q8 with its projector and Whisper Large V3. All four 5B entries remained disabled. Box started the 23,816,054,306-byte run at 06:41 UTC.
- [x] Box verified all 19 selections totaling 167,937,059,569 bytes offline at 07:26 UTC on 30 December 2026 with no errors or pending transfers.
- [x] Activate [5B](https://github.com/fishpen0/model-archive/commit/d6628746697331fb1dfbaae1ca43b1061f0da245) after [Buildkite #11](https://buildkite.com/fishpen0/model-archive/builds/11). The live plan matched 61,500,350,168 bytes across 49 files for DeepSeek R1 Distill Qwen 7B, Dolphin 3.0 Llama 3.1 8B, GPT-OSS 20B original and Qwen3 8B Base. Box started the transfer at 07:28 UTC.
- [x] Batch 5B passed the full offline audit at 08:28 UTC on 30 December 2026 with 23 verified selections totaling 229,437,409,737 bytes.

### Batch 6

- [x] Deploy [6A](https://github.com/fishpen0/model-archive/blob/753e2f497db3e23688fd53485ec7fdb1aeaaeeee/batch-6.md) after [Buildkite #12](https://buildkite.com/fishpen0/model-archive/builds/12). Box started the 80,035,129,870-byte run for DeepSeek R1 Distill Qwen 32B and Mistral 7B Instruct v0.3 at 08:52 UTC. Both Qwen4 entries remained disabled.
- [x] Box verified all 25 selections totaling 309,472,539,607 bytes offline at 12:30 UTC on 2026-12-30 with zero failures before enabling 6B.
- [x] Deploy [6B](https://github.com/fishpen0/model-archive/commit/0e159a528c512a6c534cca8fc7895e88b1595f82) after [Buildkite #13](https://buildkite.com/fishpen0/model-archive/builds/13). Box confirmed the two Qwen4 selections totaled 147,188,513,088 bytes and started the run at 12:32 UTC.
- [x] Box verified all 27 selections totaling 456,661,052,695 bytes offline at 14:49 UTC on 30 December 2026.

### Batch 7

- [x] Deploy [7A](https://github.com/fishpen0/model-archive/blob/7c74384a964bc463f8fbb23357a559046e67c74d/batch-7.md) after [Buildkite #14](https://buildkite.com/fishpen0/model-archive/builds/14). Box started the 90,915,039,624-byte transfer for Muse Glimmer and the two Gemma Heretic selections at 19:44 UTC on 30 December 2026.
- [x] Box verified 30 selections totaling 547,576,092,319 bytes offline at 21:31 UTC on 30 December 2026 before enabling 7B.
- [x] Deploy [7B](https://github.com/fishpen0/model-archive/commit/2f1a4a1e70bd614e31964e7c8d8dbd597851f8e7) after [Buildkite #15](https://buildkite.com/fishpen0/model-archive/builds/15). Box confirmed the 191,993,701,246-byte queue for both GPT-OSS 120B selections and NemoChonk and started at 21:33 UTC.
- [x] Box verified all 33 core selections totaling 739,569,793,565 bytes offline at 01:31 UTC on 31 December 2026. No failures, unverified selections or pending bytes remained. The live catalog matched every pinned revision and selection size.

## 6. Browse the archive on the web

- [x] Have `inventory` generate a static, read-only catalog in `reports/web/` from the latest complete inventory and audit results. Bundle assets locally so browsing works without the Hub. Display the snapshot time and keep the last good catalog if regeneration fails.
- [x] Group artifacts by model and show parent models, derivatives and retained revisions together. Support search and filters for publisher, capability, format, quantization, license and verification status. Distinguish requested, archived, unmanaged and failed items.
- [x] Give each selection a stable detail page with its pinned upstream link, file list, sizes, hashes, latest verification result and any available update. Show whether each hash was checked against upstream or recorded locally. Escape upstream text and exclude private paths, tokens and signed URLs.
- [x] Serve only the generated web directory through a private static HTTP service on `box` with a read-only mount. Keep the archive root, staging files and raw logs outside the web root. Catalog changes go through Git. Test that a browser can compare two revisions but cannot fetch weights or trigger writes.

Deployed [the private catalog](http://box.ferret-pound.ts.net:8745/) on Box with [worker 3b5c1c9](https://github.com/fishpen0/model-archive/commit/3b5c1c9). [Buildkite passed](https://buildkite.com/fishpen0/model-archive/builds/4) with 24 tests. See the [service runbook](../unraid/model-archive/README.md#browse-the-archive). Offline refresh preserved three verified and two requested selections. Chrome compared two revisions in a disposable fixture. Live requests for all three payload paths, traversal and raw reports returned 404. POST, PUT and DELETE returned 501. Docker inspection confirmed a single read-only web mount and a Tailscale-only port.

## 7. Monitor archive health in Grafana

- [x] Emit structured run summaries to stdout under a stable container name. Reuse [Unraid Alloy](../unraid/alloy/config.alloy) for Loki logs. Verify short-lived runs are captured and retain local reports even if monitoring is unavailable.
- [x] Write an aggregate Prometheus textfile atomically after each run. Configure Alloy's Unix exporter textfile collector and document its read-only directory mount in the [Alloy README](../unraid/alloy/README.md). Preserve the last successful sync timestamp across failures. Keep per-file details in the catalog and logs to bound metric cardinality.
- [x] Add `kubernetes/apps/observability/model-archive-dashboard/` following the [Unraid dashboard](../kubernetes/apps/observability/unraid-dashboard/app/dashboard-configmap.yaml) pattern. Register it in the observability Kustomization, depend on `monitoring` and label the ConfigMap `grafana_dashboard: "1"`. Only monitoring needs cluster resources.
- [x] Plot used, reserved and remaining bytes against the 2 TB budget, queued bytes, artifact counts, last successful sync, oldest verification and outstanding checksum failures. Link to the catalog and recent Loki errors. Show missing telemetry as unknown.
- [x] Add [alerts](alerts.md) for checksum failures, exhausted headroom, missing telemetry and no successful sync for 48 hours. Test with a corrupted fixture and a missed run. Confirm sync, verification, recovery and catalog generation still work with Grafana and the cluster offline.

[Grafana dashboard](https://grafana.ferret-pound.ts.net/d/model-archive/model-archive) and [four rules](../kubernetes/apps/observability/model-archive-dashboard/app/alerts.yaml) installed directly from the app Kustomization. Flux reconciles the dashboard and rules from the observability Kustomization on main. [Worker 580679c](https://github.com/fishpen0/model-archive/commit/580679c) passed [Buildkite](https://buildkite.com/fishpen0/model-archive/builds/5) and 26 unit tests. Box's network-disabled inventory reached Loki and exported 15 gauges with zero textfile scrape errors. All dashboard queries executed successfully. Isolated promtool simulations passed using the deployed Prometheus image. All rules evaluated healthy and inactive. Alertmanager has no notification destination configured.
