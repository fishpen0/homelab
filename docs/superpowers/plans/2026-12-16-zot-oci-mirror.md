# Zot pull-through OCI mirror Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every image pull in the cluster, and every Docker Hub pull by the CI dind daemons, goes through one in-cluster Zot cache.

**Architecture:** Zot (official chart, StatefulSet, Longhorn PVC) on a fixed MetalLB IP serves Docker Hub at its root and `ghcr.io`/`quay.io`/`registry.k8s.io` under per-registry paths. Talos `RegistryMirrorConfig` points every node's containerd at it; the ARC and Buildkite dind sidecars get `--registry-mirror`. Everything falls back to upstream when Zot is down.

**Tech Stack:** Flux HelmRelease, Zot chart `0.2.2` (app `v2.1.24`), Talos 1.14 + topf, ARC `gha-runner-scale-set` `0.15.1`, MetalLB.

**Spec:** `docs/superpowers/specs/2026-12-16-zot-oci-mirror-design.md`

## Global Constraints

- One address for every client: `http://<ZOT_IP>:5000`, `<ZOT_IP>` a free IP in `192.168.13.20–29`. Pick it in Task 1 and use the same value everywhere.
- Plain HTTP. Anonymous read only; pushes refused.
- Never set `skipFallback`. Every client must fall back to upstream.
- No image reference anywhere names the mirror.
- Sync registries, in this order: `ghcr.io` → `/ghcr.io`, `quay.io` → `/quay.io`, `registry.k8s.io` → `/registry.k8s.io`, Docker Hub (`https://registry-1.docker.io`) → root.
- `http.compat: ["docker2s2"]` (required since Zot v2.1.22). Do **not** set `preserveDigest`: in v2.1.24 it is deprecated and ignored; `docker2s2` is what keeps digests.
- Every sync registry: `onDemand: true`, `manifestCheckInterval: 1h`.
- PVC 30Gi, storage class `longhorn`. Retention: tags and untagged entries kept if pulled within `720h`.
- Web UI on; CVE scanning off. Metrics on, scraped by kube-prometheus-stack.
- Commits: one-line Conventional Commits, no trailers (repo rule).
- Apply Talos changes only after Zot is verified (Task 1 done).

## Review Focus

1. **A ghcr/quay/k8s image falls through to Docker Hub.** Expected: never; the Docker Hub registry `exclude`s the other prefixes. Test in Task 1 step 6.
2. **Digest-pinned pull** (`postgres:18@sha256:…`). Expected: Zot returns the upstream digest unchanged. Task 1 step 6.
3. **Push attempt.** Expected: refused (401/403). Task 1 step 6.
4. **Zot down while nodes and dind point at it.** Expected: pulls still succeed after a short delay. Task 4 step 3.
5. **Multi-arch image from an arm64 client.** Expected: Zot serves the arm64 child, not amd64. Task 1 step 6 (pull with `--platform linux/arm64`).

---

### Task 1: Zot app

**Files:**
- Create: `kubernetes/apps/zot/kustomization.yaml` (resources: `zot`)
- Create: `kubernetes/apps/zot/zot/kustomization.yaml` (resources: `ks.yaml`)
- Create: `kubernetes/apps/zot/zot/ks.yaml`
- Create: `kubernetes/apps/zot/zot/app/{kustomization,namespace,helmrepository,helmrelease,servicemonitor}.yaml`
- Modify: `kubernetes/apps/kustomization.yaml` (add `zot`, alphabetical)

**Interfaces:**
- Produces: `<ZOT_IP>` and the endpoint `http://<ZOT_IP>:5000`; local paths `/<repo>` (Docker Hub), `/ghcr.io/<repo>`, `/quay.io/<repo>`, `/registry.k8s.io/<repo>`. Tasks 2–4 use these.

- [ ] **Step 1: Pick `<ZOT_IP>`.** Get a kubeconfig (`talosctl kubeconfig -n 192.168.13.10`), run `kubectl get svc -A -o wide | grep LoadBalancer`, choose the lowest unused IP in `.20–.29`. Record it in the HelmRelease comment.

- [ ] **Step 2: Write the manifests.** Follow `kubernetes/apps/verdaccio/` for layout.
  - `namespace.yaml`: `zot`.
  - `helmrepository.yaml`: `zot` in `flux-system`, `url: https://zotregistry.dev/helm-charts`.
  - `ks.yaml`: name `zot`; `dependsOn`: `flux-system`, `longhorn`, `metallb-config`, `monitoring`; `healthChecks` on HelmRelease `zot/zot`.
  - `helmrelease.yaml`: chart `zot` `0.2.2`. Values:
    - `persistence: true`, `pvc: {create: true, storage: 30Gi, storageClassName: longhorn}` (the chart then renders a StatefulSet).
    - `service: {type: LoadBalancer, port: 5000, annotations: {metallb.io/loadBalancerIPs: <ZOT_IP>}}`
    - `resources`: requests `cpu: 100m`, `memory: 256Mi`; limits `memory: 1Gi`.
    - `metrics.enabled: true`, `metrics.serviceMonitor.enabled: false` (the chart's ServiceMonitor can't carry the `release` label Prometheus selects on; see `servicemonitor.yaml`).
    - `config` (the chart renders it to a Secret as `config.json`), containing:
      - `distSpecVersion: 1.1.1`
      - `storage`: `rootDirectory: /var/lib/registry`, `dedupe: true`, `gc: true`, `gcDelay: 1h`, `gcInterval: 24h`, `retention: {delay: 24h, policies: [{repositories: ["**"], deleteUntagged: true, keepTags: [{patterns: [".*"], pulledWithin: 720h}], keepUntagged: {pulledWithin: 720h}}]}`
      - `http`: `address: 0.0.0.0`, `port: "5000"`, `compat: [docker2s2]`, `accessControl: {repositories: {"**": {anonymousPolicy: [read]}}}`
      - `log.level: info`
      - `extensions.sync`: `enable: true`, `registries` in the Global Constraints order. Each: `urls`, `onDemand: true`, `tlsVerify: true`, `manifestCheckInterval: 1h`, `manifestCheckTimeout: 10s`. Content: `[{prefix: "**", destination: "/ghcr.io"}]` (likewise `/quay.io`, `/registry.k8s.io`). Docker Hub: `content: [{prefix: "**"}]`, `exclude: ["ghcr.io/**", "quay.io/**", "registry.k8s.io/**"]`.
      - `extensions.search: {enable: true}` with no `cve` block; `extensions.ui: {enable: true}`; `extensions.metrics: {enable: true, prometheus: {path: /metrics}}`.
  - `servicemonitor.yaml`: like `kubernetes/apps/longhorn-system/longhorn-monitoring/app/servicemonitor.yaml`: label `release: kube-prometheus-stack`, port `zot`, path `/metrics`, selector `app.kubernetes.io/name: zot`, `app.kubernetes.io/instance: zot`.

- [ ] **Step 3: Render offline.**
  Run: `kubectl kustomize kubernetes/apps/zot/zot/app` and `helm template zot zot --repo https://zotregistry.dev/helm-charts --version 0.2.2 -n zot -f <values extracted with yq>`
  Expected: a StatefulSet with a 30Gi `longhorn` volumeClaimTemplate mounted at `/var/lib/registry`; a `LoadBalancer` Service with the MetalLB annotation; the Secret's `config.json` contains `docker2s2`, four registries in order, and the `exclude` list.

- [ ] **Step 4: Commit, push the branch, merge to `main`** (Flux deploys from `main`; nothing points at Zot yet, so this is safe).
  ```bash
  git commit -m "feat(zot): add in-cluster pull-through OCI mirror"
  ```

- [ ] **Step 5: Wait for it.**
  Run: `flux get kustomizations zot` and `kubectl -n zot get pods,svc,pvc`
  Expected: Ready; Service `EXTERNAL-IP` is `<ZOT_IP>`; PVC Bound. `kubectl -n zot logs sts/zot` has no config errors.

- [ ] **Step 6: Verify behaviour** (from the Mac, `crane` with `--insecure`; `R=<ZOT_IP>:5000`):
  - `crane digest --insecure $R/library/alpine:3.22` equals `crane digest docker.io/library/alpine:3.22`; Zot log shows a sync. Second call: no new sync.
  - `crane digest --insecure $R/ghcr.io/project-zot/zot:v2.1.24` equals upstream; log shows the sync went to `ghcr.io` only.
  - `crane digest --insecure $R/ghcr.io/project-zot/does-not-exist:x` fails, and the log shows **no** request to `registry-1.docker.io` (Review Focus 1).
  - `crane manifest --insecure $R/library/postgres@sha256:e754b839f447639b7004895f4d8a4bfcb4e9dbe3a1bc035f27f646562a16fd61` succeeds, and `crane digest` of the same returns that digest (Review Focus 2).
  - `crane config --insecure --platform linux/arm64 $R/library/node:26-trixie | jq -r .architecture` prints `arm64` (Review Focus 5).
  - `crane copy --insecure docker.io/library/busybox:1.37 $R/pushtest/busybox:1` fails with 401 or 403 (Review Focus 3).
  - `curl -s http://$R/metrics | head` returns Prometheus text; `http://$R/home` opens the UI. If `/metrics` needs auth, add `http.accessControl.metrics.anonymousPolicy: [read]` and repeat.
  - Prometheus target for `zot` is up (`kubectl -n observability port-forward` or Grafana Explore: `up{namespace="zot"}`).

  If any check fails, fix the config and repeat from Step 4.

---

### Task 2: Talos node mirrors

**Files:**
- Create: `talos/all/40-registry-mirrors.yaml`

**Interfaces:**
- Consumes: `<ZOT_IP>` and the paths from Task 1.

- [ ] **Step 1: Write the patch.** A short header comment (what it does; fallback stays on), then four `apiVersion: v1alpha1` / `kind: RegistryMirrorConfig` documents:
  - `name: docker.io`, `endpoints: [{url: http://<ZOT_IP>:5000}]`
  - `name: ghcr.io`, `endpoints: [{url: http://<ZOT_IP>:5000/v2/ghcr.io, overridePath: true}]`
  - `name: quay.io`, same shape with `/v2/quay.io`
  - `name: registry.k8s.io`, same shape with `/v2/registry.k8s.io`

- [ ] **Step 2: Render and validate offline.**
  Run (via mise, in `talos/`): `topf render -o output` then `talosctl validate --mode metal -c output/<node>.yaml` for one node, the same way the `talos-validate` step in `.buildkite/pipeline.yml` does it.
  Expected: valid; each rendered node config contains the four `RegistryMirrorConfig` docs.

- [ ] **Step 3: Commit and push the branch**; the Buildkite `talos-validate` step passes.
  ```bash
  git commit -m "feat(talos): mirror registries through zot"
  ```

- [ ] **Step 4: Dry run.** Symlink the main checkout's `talos/age-key.txt` into this worktree's `talos/`. Run `mise exec -- topf apply --dry-run`.
  Expected: the diff adds only the four registry docs, and says whether a reboot is needed. If it says reboot, stop and tell the user before going on.

- [ ] **Step 5: Apply node by node** (`topf --confirm=false apply`, one node at a time: n4, n3, n2, n1). After each node:
  - `talosctl -n <node-ip> read /etc/cri/conf.d/hosts/docker.io/hosts.toml` shows `http://<ZOT_IP>:5000`.
  - `talosctl -n <node-ip> image pull --namespace cri docker.io/library/busybox:1.37` succeeds, and Zot's log shows the request.
  - `kubectl get nodes` all Ready; no new pod failures.

- [ ] **Step 6: Merge to `main`** once all four nodes are done (the repo must match the nodes).

---

### Task 3: ARC runners' dind through the mirror

**Files:**
- Modify: `kubernetes/apps/arc-systems/paparazzi-runners/app/helmrelease.yaml`
- Modify: `kubernetes/apps/arc-systems/paparazzi-runners/app/limitrange.yaml` (comment only)

**Interfaces:**
- Consumes: `<ZOT_IP>`.

- [ ] **Step 1: Capture today's pod spec.** Run `kubectl -n arc-paparazzi get autoscalingrunnerset paparazzi-runners -o yaml > <scratchpad>/arc-before.yaml`. Keep it to compare in Step 3.

- [ ] **Step 2: Replace `containerMode: dind` with the expanded template.** Remove `containerMode`. Under `template.spec`, write out what chart `0.15.1` generates for dind (its `values.yaml` documents it), with these differences:
  - `initContainers[0]` `init-dind-externals`: image `ghcr.io/actions/actions-runner:2.339.0` (same pin as the runner), `command: ["cp", "-r", "/home/runner/externals/.", "/home/runner/tmpDir/"]`, mount `dind-externals` at `/home/runner/tmpDir`.
  - `initContainers[1]` `dind`: image `docker:29-dind`, `restartPolicy: Always`, `privileged: true`, env `DOCKER_GROUP_GID: "123"`, args `dockerd`, `--host=unix:///var/run/docker.sock`, `--group=$(DOCKER_GROUP_GID)`, `--registry-mirror=http://<ZOT_IP>:5000`, `--insecure-registry=<ZOT_IP>:5000`; `startupProbe` exec `docker info`, `initialDelaySeconds: 0`, `failureThreshold: 24`, `periodSeconds: 5`; mounts `work` → `/home/runner/_work`, `dind-sock` → `/var/run`, `dind-externals` → `/home/runner/externals`; resources = today's LimitRange values (requests `cpu: 250m`, `memory: 512Mi`; limits `cpu: "2"`, `memory: 4Gi`).
  - `containers[0]` `runner`: keep the existing image, command and resources; add env `DOCKER_HOST=unix:///var/run/docker.sock`, `RUNNER_WAIT_FOR_DOCKER_IN_SECONDS="120"`; mounts `work` → `/home/runner/_work`, `dind-sock` → `/var/run`.
  - `volumes`: `work`, `dind-sock`, `dind-externals`, all `emptyDir: {}`.
  - Keep `topologySpreadConstraints`. Update the comments: the old "dind sidecar can't be set from values" line no longer holds; say why containerMode is expanded (mirror flags).
  - `limitrange.yaml` comment: the dind sidecar now sets its own resources; the LimitRange covers the init container.

- [ ] **Step 3: Compare.** After merge, Flux applies it. Run `kubectl -n arc-paparazzi get autoscalingrunnerset paparazzi-runners -o yaml` and diff its `spec.template.spec` against Step 1's capture.
  Expected: only the image pins, the two new dind args, the dind resources, and comment-free ordering differences.

- [ ] **Step 4: Commit and merge.**
  ```bash
  git commit -m "feat(arc): route runner dind pulls through zot"
  ```

- [ ] **Step 5: Verify with a real run.** Ask the user to trigger (or wait for) a Paparazzi GitHub workflow run on `paparazzi-runners`.
  Expected: the `e2e` job passes; Zot's log shows `library/node` (`26-trixie-slim`) and `library/postgres` requests while it ran.

---

### Task 4: Buildkite dind, the #105 retry, and the fallback check

**Files:** none in this repository.

- [ ] **Step 1: Hand over the address.** Send the Paparazzi Orchestrator session (`local_7a648de1-91c9-42fa-992d-bfd5deda2fd4`) the endpoint `http://<ZOT_IP>:5000`, that it is plain HTTP (so `--insecure-registry=<ZOT_IP>:5000` too), and ask it to add both flags to the test step's dind sidecar and retry paparazzi-app/paparazzi#105's test jobs.

- [ ] **Step 2: Confirm the retry.** When it reports back, check yourself: the three `:vitest: test N` jobs passed, and Zot's log shows `library/postgres:19-alpine` and `testcontainers/ryuk` served. On the next build, no sync log lines for them.

- [ ] **Step 3: Fallback check** (Review Focus 4). `kubectl -n zot scale sts/zot --replicas=0`. Then `kubectl run fallback-test --rm -it --restart=Never --image=docker.io/library/busybox:1.36 -- true` (a tag not yet cached).
  Expected: the pod runs; pull time is a few seconds longer. Scale back to 1 and confirm Ready. Record the measured delay in the spec's Failure behaviour section.

- [ ] **Step 4: Record what's left.** Add the answers to the spec's "Left to the builder" items (Talos reboot or not; what Zot did on a 429 during a manifest check, if observed) and commit.
  ```bash
  git commit -m "docs(zot): record rollout findings"
  ```
