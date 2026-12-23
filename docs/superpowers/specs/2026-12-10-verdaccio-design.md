# Verdaccio pull-through npm cache

Status: draft, awaiting approval.

## Why

Paparazzi CI on Buildkite downloads every package fresh in every job ("reused 0").
In build #7, installs of the same 375 packages took 23 s to 2 min 21 s, and an
earlier build logged npm registry requests of 13 s and 61 s and tarballs at
0-1 KiB/s. A cache inside the cluster should serve repeat downloads locally.

## Goals

- Buildkite job pods fetch npm packages through an in-cluster cache.
- A second build of the same commit gets its tarballs from the cache.

## Non-goals

- GitHub (ARC) runners: their installs already take 6-28 s.
- Docker images, PyPI, `apt`, the Chromium download.
- Hosting private packages, or use from outside the cluster.
- Finding the cause of the network stalls. That is a separate investigation;
  a cache would only hide them.

## Approaches

| Option | Trade-off |
|---|---|
| **Verdaccio in the cluster** (chosen) | Deployed by Flux like other apps; a service to maintain |
| Verdaccio on Unraid | Usable by the whole LAN; hand-configured, and CI would depend on Unraid |
| pnpm store on each node (`hostPath`) | No service, but any job can write to a store that other builds trust |

## Design

**App** `kubernetes/apps/verdaccio/verdaccio/`, in its own `verdaccio` namespace,
laid out as in CLAUDE.md ("Adding New Apps").

- HelmRelease of the official chart `verdaccio` 7.6.0 (Verdaccio 7.1.1) from
  `https://charts.verdaccio.org`.
- ClusterIP service only, no ingress:
  `http://verdaccio.verdaccio.svc.cluster.local:4873`.
- Longhorn PVC, 20 GiB. One replica, with `Recreate` strategy because the volume
  is ReadWriteOnce.
- `ks.yaml`: `dependsOn: longhorn`, `healthChecks` on the HelmRelease.
- CPU and memory requests and limits set; the chart sets none.

**Verdaccio config**

- One uplink, `registry.npmjs.org`, for all packages.
- `access: $all`; nobody can publish; sign-up disabled (`max_users: -1`).
- Web UI off.

**Pointing jobs at it** (this repo, `buildkite/agent-stack-k8s`)

- Set `pnpm_config_registry` on job command containers, so Paparazzi's
  `pipeline.yml` does not change. `runuser -u node` keeps the environment.
- The Buildkite `ks.yaml` does not depend on Verdaccio. If Verdaccio is down,
  installs fail; the fix is to remove the variable.

Paparazzi's `pnpm-lock.yaml` has no npm registry URLs, so the setting redirects
its downloads.

## Fallback

To bypass Verdaccio, remove `configmap.yaml` from the Buildkite kustomization.
The reference is `optional`, so new jobs still start and use npm directly.

## Verification

1. `curl` a package's metadata through the service from a pod.
2. Run the same commit twice. Compare install times, and check in Verdaccio's log
   that the second run's tarballs came from storage, not the uplink.
3. Confirm a publish attempt is refused.

## Limits

- The first fetch of each package still comes from npm and can still stall.
- All jobs share one cache. Jobs cannot write to it directly, and pnpm checks
  each tarball against the lockfile's integrity hash.

## Fast follow

Wanted soon after: the same cache for GitHub (ARC) runners and other consumers,
across the cluster and the LAN.

- In-cluster consumers can use the service URL from day one.
- LAN access: change the service to a MetalLB `LoadBalancer` and add an AdGuard
  DNS rewrite. The cache stays read-only, so exposing it adds no write path.
- Verdaccio only speaks the npm protocol. PyPI and Docker need their own caches.

## Left to the implementer

Exact resource values, how to inject the variable through the agent-stack chart
(verify it against chart 0.54.0), and whether pnpm 12.27 needs anything beyond
that variable (verify in the first test build).
