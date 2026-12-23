# Zot pull-through OCI mirror

Status: approved 2026-12-16; rolled out 2026-12-17 (#138–#142).

## Why

On 2026-12-17 ~00:47Z every `:vitest: test N` job of Paparazzi build 172
(paparazzi-app/paparazzi#105) failed, and failed again on retry:

```
failed to resolve reference "docker.io/library/postgres:19-alpine":
unexpected status from HEAD request to https://registry-1.docker.io/v2/library/postgres/manifests/19-alpine:
429 Too Many Requests
```

The test step runs a `docker:29-dind` sidecar with `/var/lib/docker` on an
`emptyDir`, so every job pulls `postgres:19-alpine` and `testcontainers/ryuk`
from Docker Hub anonymously. About thirty builds that day, each with
`parallelism: 3`, used up the anonymous limit for the house's single public IP.

The owner wants two things: CI that doesn't fail on upstream rate limits, and
faster pulls with less dependence on the internet. A Docker Hub login alone
would fix the first and not the second.

## Goals

- Every image pull in the cluster goes through one in-cluster cache, with no
  change to image names, charts or manifests. That covers the kubelet pulls
  through each Talos node's containerd, and Docker Hub pulls made by Docker
  daemons inside pods: the Buildkite test step's dind sidecar and the GitHub
  (ARC) runners' dind sidecar.
- Mirrored registries: Docker Hub, `ghcr.io`, `quay.io`, `registry.k8s.io`.
- A repeat pull of a cached image does not touch the upstream registry beyond,
  at most, one manifest check per tag per hour.
- If the cache is down, pulls fall back to the real registry and still succeed.

## Non-goals

- Pushing images, or hosting private images. The mirror is read-only.
- A layer cache for `docker build` (`--cache-from`/`--cache-to`). Buildkite
  builds no Paparazzi images today.
- Docker Hub login for the cache's upstream pulls. A follow-up if cold misses
  still hit 429s.
- LAN clients (laptop, desktop, Unraid). The address is on the LAN, so this is
  possible later, but nothing outside the cluster is configured now.
- `gcr.io`, `mcr.microsoft.com` and other registries nothing here pulls from.
- Vulnerability scanning (Zot's `scrub`/CVE features).

## Anti-goals

- Image references in repos or charts that name the mirror. Redirection is done
  by node and daemon config only.
- The mirror becoming a hard dependency. No `skipFallback`.
- Rewriting TLS for upstream hostnames (DNS hijacking with our own CA).

## Constraints

- **Location:** in the cluster, deployed by Flux, as the owner decided (not on
  Unraid, despite the stateless-cluster direction).
- **ARM64** (RK3588 nodes).
- **Talos nodes cannot use cluster DNS**, so the node mirror config needs a
  fixed IP, not a Service name.
- **Docker's `--registry-mirror` only applies to Docker Hub and accepts a bare
  host with no path.** Docker Hub must therefore be served at the mirror's root.
- **No TLS:** clients reach the mirror over plain HTTP. Talos endpoints take
  `http://`; dockerd needs `--insecure-registry`.

## Approaches

| Option | Trade-off | Outcome |
|---|---|---|
| **Zot** | One binary and one PVC; mirrors several upstreams from one instance; Docker Hub can sit at the root; ARM64 image; official chart | **Chosen** |
| Reference registry (`registry:2`) | Most proven; but one instance per upstream (four Deployments), no useful metrics | Rejected: more pieces for the same result |
| Harbor | UI, upstream manifest checks don't count toward Docker Hub's limit, serves cache on upstream 429; but core, portal, jobservice, registry, registryctl, nginx, exporter, Postgres and Valkey; official ARM64 only since v2.16.0 (2026-11-10); proxy-cache projects always sit under a path, so dockerd can't use them without an nginx rewrite in front | Rejected for now, kept in reserve if we later want a registry we push to (scanning, signing, replication) |
| Spegel (peer-to-peer from node containerd stores) | Stateless, fits the direction; but the first pull of every image still goes upstream, and it can't serve the dind daemons | Rejected: doesn't fix the failing case |
| DNS rewrite of registry hostnames | Transparent to every client; but breaks TLS unless every node, image and sidecar trusts our own CA | Rejected: anti-goal |

## Design

### How pulls reach the mirror

```
pod image      ─► node containerd ─(Talos RegistryMirrorConfig)─► Zot ─► upstream
Testcontainers ─► dind dockerd    ─(--registry-mirror)──────────► Zot ─► Docker Hub
```

### How Zot routes requests (verified in Zot's source)

Zot's on-demand sync (`pkg/extensions/sync/on_demand.go`,
`content.go`, v2.1.24) tries the configured upstream registries in config
order. Each registry is skipped unless the requested local repository matches
its content rule (`destination` + `prefix`). The first registry that succeeds
wins. So:

- `ghcr.io`, `quay.io`, `registry.k8s.io` are each mapped under their own
  destination (`/ghcr.io`, `/quay.io`, `/registry.k8s.io`) and listed first.
- Docker Hub is mapped at the root (prefix `**`, no destination) and listed
  last.

A request for `library/postgres` matches only the Docker Hub rule. A request
for `ghcr.io/pnpm/pnpm` matches `ghcr.io` first. The Docker Hub registry
also `exclude`s `ghcr.io/**`, `quay.io/**` and `registry.k8s.io/**`, so a
failed ghcr/quay/k8s lookup never falls through to Docker Hub.

containerd also sends `?ns=<registry>` on mirror requests; Zot ignores it
(open feature request zot#4187), which is why the path layout carries the
routing.

### App

`kubernetes/apps/zot/zot/`, in its own `zot` namespace, laid out per CLAUDE.md
("Adding New Apps").

- HelmRelease of the official `zot` chart (`project-zot/helm-charts`, app
  v2.1.24, image `ghcr.io/project-zot/zot`, linux/arm64 verified in its
  manifest).
- One replica. With `persistence: true` the chart renders a StatefulSet with a
  volumeClaimTemplate.
- Longhorn PVC, 30 GiB.
- Service `type: LoadBalancer` with a fixed MetalLB IP from the `.20–.29`
  pool, port 5000, plain HTTP. Every client uses this one address:
  `http://<ip>:5000`.
- `ks.yaml`: `dependsOn` `flux-system`, `longhorn`, `metallb-config`, `monitoring`;
  `healthChecks` on the HelmRelease.
- CPU and memory requests and a memory limit set.
- Metrics extension on, with our own ServiceMonitor labelled
  `release: kube-prometheus-stack` (the chart's can't carry that label).
- Web UI on (the owner wants to look around): Zot's `ui` and `search`
  extensions, served on the same port. Read-only like the rest. CVE scanning
  inside `search` stays off.

### Zot config

- `http.compat: ["docker2s2"]`. Since v2.1.22 Zot rejects Docker-format
  images without it.
  It is also what keeps upstream digests, so digest-pinned pulls
  (`postgres:18@sha256:…`) work. (`preserveDigest` is deprecated and ignored
  in v2.1.24.)
- Sync, all registries `onDemand: true`, `manifestCheckInterval: 1h`, so a
  cached tag is checked upstream at most once an hour instead of on every pull
  (the default is every pull). `manifestCheckTimeout: 10s`, so an unreachable
  upstream fails fast and the stored manifest is served.
- Registry order and mapping:
  1. `https://ghcr.io` → `/ghcr.io`
  2. `https://quay.io` → `/quay.io`
  3. `https://registry.k8s.io` → `/registry.k8s.io`
  4. `https://registry-1.docker.io` → root
- Anonymous read only. Nobody can push.
- Storage: `gc: true`, `dedupe: true`. Retention: keep tags pulled in the last
  30 days, keep digest-only (untagged) entries pulled in the last 30 days,
  delete everything else. Cache entries come back on the next pull, so a short
  window costs one upstream pull, not an outage.

### Talos

A new patch `talos/all/40-registry-mirrors.yaml` with four
`RegistryMirrorConfig` documents:

| Registry | Endpoint | `overridePath` |
|---|---|---|
| `docker.io` | `http://<ip>:5000` | no |
| `ghcr.io` | `http://<ip>:5000/v2/ghcr.io` | yes |
| `quay.io` | `http://<ip>:5000/v2/quay.io` | yes |
| `registry.k8s.io` | `http://<ip>:5000/v2/registry.k8s.io` | yes |

Fallback to the upstream stays on (the default). Applied with `topf apply`
node by node, checking `kubectl get nodes` and pods between nodes. Applied
only after Zot is up and verified.

### dind sidecars

Both Docker daemons get `--registry-mirror=http://<ip>:5000` and
`--insecure-registry=<ip>:5000`. dockerd falls back to Docker Hub when the
mirror fails.

**GitHub (ARC) runners (this repository).**
`kubernetes/apps/arc-systems/paparazzi-runners/app/helmrelease.yaml` uses
`containerMode: type: dind`. The chart's built-in dind sidecar takes no extra
args (the file's own comment: it "can't be set from values"). Replace
`containerMode: dind` with the runner pod template written out in full: the
runner container, a dind sidecar with the two flags, and the shared volumes
and environment (`DOCKER_HOST` and so on) that `containerMode: dind` sets up
today. The sidecar also gets explicit resource requests and limits instead of
the LimitRange defaults. Paparazzi's `e2e` job runs here: it builds the app
image `FROM node:26-trixie-slim`, starts PostgreSQL, and in the full tier
builds and runs stash-box, all through this daemon with an empty cache.

**Buildkite test step (Paparazzi repository).** The test step's
`docker:29-dind` sidecar is defined in Paparazzi's `.buildkite/pipeline.yml`.
The Paparazzi Orchestrator session owns that file and has offered to make the
change; send it the address (and that it is plain HTTP) once Zot is verified.

## Failure behaviour

- **Zot down, Service up (no endpoints):** connection refused at once
  (kube-proxy REJECT), then a direct pull. Measured 2026-12-17 with Zot scaled
  to 0: refused in 6 ms; an uncached `busybox:1.35` pod pulled in 2.2 s; an
  uncached ghcr image on n4 in 5 s.
- **Zot up but upstream slow:** a cold miss is synced whole before Zot
  answers (no `stream`, default `syncTimeout`), and clients don't fall back
  while the connection is open. Worth evaluating `stream: true` if this bites.
- **Cold cluster boot:** until MetalLB announces .20 and kube-proxy has rules,
  each mirror request costs about an ARP timeout (~3 s) before fallback.
- **Large cache, slow restart:** Zot walks its store before listening; the
  startup probe allows ~5 minutes (`failureThreshold: 30`).
- **Cluster rebuilt:** Zot's own image comes from `ghcr.io`, which falls back
  to upstream while Zot isn't there. No bootstrap loop.
- **Cold miss during a Docker Hub 429:** still fails, as today, but only once
  per image instead of once per job.

## Rollback

Remove the Talos patch and `topf apply`; remove the dind flags (for ARC,
revert to `containerMode: dind`). While any of them is still in place, Zot
being down only costs the fallback delay.

## Rollout order and done

1. Zot deployed and verified (verification steps 1–3).
2. Talos patch, node by node (step 4).
3. ARC runner change, then a Paparazzi GitHub workflow run (step 5).
4. Send the address to the Paparazzi Orchestrator; it changes the Buildkite
   pipeline and retries paparazzi-app/paparazzi#105 (step 6).
5. Fallback check (step 7).

Done when #105's test jobs pass with Zot serving their images and step 7
passes.

## Verification

1. From a pod: pull `library/alpine` and `ghcr.io/<some image>` through Zot's
   IP with `crane` or `skopeo`; Zot's log shows a sync, and a second pull
   doesn't.
2. Pull a digest-pinned image through Zot; the digest matches upstream.
3. A push is refused.
4. After the Talos apply: a new pod with a not-yet-cached Docker Hub image
   pulls, and Zot's log shows the request.
5. After the ARC change: a Paparazzi GitHub workflow run's `e2e` job passes,
   and Zot's log shows `node:26-trixie-slim` and `postgres` requests from it.
6. After the Paparazzi pipeline change: retry #105's test jobs; they pass and
   Zot serves `postgres:19-alpine` and `ryuk`. A second build shows no upstream
   sync for them.
7. Scale Zot to 0, start a pod with a new image: it still pulls (fallback).

## Left to the builder

- The exact MetalLB IP. Pick a free one in `.20–.29` from the live cluster.
- Chart version (latest that ships app v2.1.24 or newer), and how the chart
  takes the config (`config` vs `configFiles`/`mountConfig`).
- Exact config key spellings (`manifestCheckInterval`,
  retention fields, `accessControl` for anonymous read-only). Verify against
  the v2.1.24 docs or source.
- Resource values.
- Whether Talos picks up mirror changes without a reboot. Check with
  `topf apply --dry-run` and on the first node.
- What Zot does when the hourly manifest check gets a 429 while a cached copy
  exists. Test it if practical; record the answer either way.
- The exact pod template that reproduces `containerMode: dind` for the ARC
  runner scale set chart in use. Render the current release to see what it
  generates, and verify against that chart version.

### Answers found during rollout (2026-12-16/17)

- IP `192.168.13.20`; chart `0.2.2`, config via `config` with
  `configFiles.config.json: null` (the chart refuses both).
- `/metrics` needs `http.accessControl.metrics.anonymousPolicy: [read]`.
- `preserveDigest` is deprecated in v2.1.24; `docker2s2` keeps digests.
- Talos applied the mirrors with `NO_REBOOT`. The same apply rewrote a stale
  installer tag (v1.14.2 to v1.14.7, matching the running nodes).
- A 429 or timeout on the hourly check: Zot serves the cached copy (v2.1.24
  `routes.go`, per the final review's source reading).
- ARC: chart 0.15.1's dind template reproduced exactly; the live spec differs
  only by the mirror flags, `docker:29-dind`, dind resources and volume order.
- The Paparazzi GitHub `e2e` job runs on `ubuntu-latest`, so ARC's dind was
  verified by running its live container spec on its own instead.

## Calls made without the owner (check these)

- 30 GiB PVC, 30-day retention by last pull, `manifestCheckInterval: 1h`.
- Anonymous upstream pulls; Docker Hub login deferred.
- Plain HTTP on a LAN IP, anonymous read-only.
- `quay.io` and `registry.k8s.io` mirrored alongside Docker Hub and `ghcr.io`.
- Metrics and a ServiceMonitor on.
- Rollout order and the definition of done above.
