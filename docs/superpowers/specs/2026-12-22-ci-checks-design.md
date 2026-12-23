# CI checks: render the cluster, check secrets, enforce the result

## Why

Renovate merges patch and digest updates straight to `main` on the strength of
the Buildkite check, and that check never builds an app: `kubectl kustomize
kubernetes/apps` emits only the Flux `Kustomization` objects. No chart is
rendered, and the `main: required checks` ruleset has no rules.

## Goals

- A broken app manifest, chart version or chart value fails the build.
- An unencrypted secret fails the build.
- A failing build stops Renovate merging.

Not goals: catching runtime failures (probes, memory, DNS), posting rendered
diffs, or testing against the live cluster.

## Approaches

1. Fix the basics only: build every `app/` folder, no new tools. Misses chart
   problems.
2. Add `flate test`: renders every Kustomization and HelmRelease offline.
3. Add `flate diff` PR comments: helps review, blocks nothing.

**Chosen: 1 and 2**, with `flate` approved as a new tool. Since `flate test`
builds every Flux path, it replaces the separate build-each-folder loop.

## Design

In `.buildkite/pipeline.yml`:

- **`flux-test` replaces the `kustomize` step.** `alpine/k8s` with
  `ghcr.io/home-operations/flate:0.8.2` mounted as an image volume, as
  `talos-validate` does for `talosctl`. It overwrites each `*.sops.yaml` under
  `kubernetes/` with a uniquely named stub Secret, then runs
  `flate test all -p ./kubernetes`, with `--kube-version` read from
  `talos/topf.yaml`. Runs on every build.
- **New `secrets-check` step.** Fails if a `*.sops.yaml` under `kubernetes/` or
  `talos/` lacks SOPS metadata or has a plaintext value under `data` or
  `stringData` (for Talos, any plaintext secret value), or if any other file
  declares `kind: Secret`. It reads the checkout before any stubbing.

In `mise.toml`: pin `flate` 0.8.2 so the same test runs locally. Keep the image
tag in step, as for `talosctl` and `topf`.

On GitHub: add a required status check, `buildkite/homelab`, to the existing
ruleset. The admin bypass stays, so direct pushes and fixes during a cluster
outage (CI runs on this cluster) still work.

## Trial results (flate 0.8.2, this repo)

- Unmodified repo: the tailscale Kustomization fails, because SOPS encrypted
  `apiVersion` and `kind`. With stubbed secrets: 68 passed, about 6s uncached.
- Caught: missing chart version, value of the wrong type, unknown value key
  (charts with a schema), duplicate YAML key, missing resource file, broken
  `flux-system` kustomization.
- Missed: unknown field on a HelmRelease. That needs schema validation
  (`kubeconform`), which is not approved and is left out.
- Three existing warnings, values the chart ignores: `longhorn` `priorityClass`,
  `alloy` `tolerations`, `loki` `grafana`. They do not fail the build. Fixing
  them is separate work.

## Risks

A chart repository being down fails the build and delays merges until a retry.

## Done when

- The new steps pass on the branch.
- A deliberately bad chart version fails the build on a throwaway commit.
- The ruleset lists the required check.
