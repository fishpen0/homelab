# Verdaccio npm Cache Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Buildkite job pods fetch npm packages through an in-cluster Verdaccio cache, then open it to GitHub runners and the LAN.

**Architecture:** Verdaccio runs from its official chart in its own namespace with a Longhorn volume. Buildkite command containers get `pnpm_config_registry` from a ConfigMap through the agent stack's `default-command-params.envFrom`, so Paparazzi's pipeline does not change.

**Tech Stack:** Flux, Helm chart `verdaccio` 7.6.0 (app 7.1.1), agent-stack-k8s 0.54.0, MetalLB.

**Spec:** [2026-12-10-verdaccio-design.md](../specs/2026-12-10-verdaccio-design.md)

## Global Constraints

- Everything deploys via HelmRelease; every directory's `kustomization.yaml` lists its resources.
- Service URL: `http://verdaccio.verdaccio.svc.cluster.local:4873`.
- Read-only proxy of `registry.npmjs.org`: no publishing, no sign-up, no web UI.
- Longhorn PVC, 20 GiB; one replica, `Recreate`.
- Conventional one-line commits, no co-author trailer.
- Branch from current `origin/main`. A merge to `main` deploys; ask before pushing or merging.

## Review Focus

- npm stalls on an uncached package: Verdaccio must not mark npm down for minutes and fail later installs (uplink settings, Task 1).
- Six jobs install at once against a cold cache: no OOM kill or restart (Task 2, Step 6).
- Verdaccio is down: installs fail, and deleting the ConfigMap restores direct npm access for new jobs (Task 2, Step 7).
- Cluster powers off and on: cached packages survive (Task 1, Step 6).
- Volume fills: not handled here; check usage after a week and note that Verdaccio does not evict.

---

### Task 1: Deploy Verdaccio

**Files:**
- Create: `kubernetes/apps/verdaccio/kustomization.yaml`
- Create: `kubernetes/apps/verdaccio/verdaccio/{ks.yaml,kustomization.yaml}`
- Create: `kubernetes/apps/verdaccio/verdaccio/app/{kustomization,namespace,helmrepository,helmrelease}.yaml`
- Modify: `kubernetes/apps/kustomization.yaml` (add `- verdaccio`)

**Interfaces:**
- Produces: Service `verdaccio` in namespace `verdaccio`, port 4873; Flux Kustomization `verdaccio`.

- [ ] **Step 1: Write the manifests**

Follow the layout of `kubernetes/apps/buildkite/agent-stack-k8s/`. `HelmRepository` `verdaccio` in `flux-system`, URL `https://charts.verdaccio.org`. `ks.yaml` has `dependsOn: [flux-system, longhorn]` and a `healthChecks` entry for HelmRelease `verdaccio/verdaccio`.

HelmRelease values:

```yaml
strategy:
  type: Recreate
persistence:
  storageClass: longhorn
  size: 20Gi
resources:
  requests: {cpu: 100m, memory: 256Mi}
  limits: {memory: 1Gi}
configMap: |
  storage: /verdaccio/storage/data
  web:
    enable: false
  auth:
    htpasswd:
      file: /verdaccio/storage/htpasswd
      max_users: -1
  uplinks:
    npmjs:
      url: https://registry.npmjs.org/
      timeout: 60s
      max_fails: 5
      fail_timeout: 30s
      agent_options: {keepAlive: true, maxSockets: 40, maxFreeSockets: 10}
  packages:
    '@*/*':
      access: $all
      publish: $authenticated
      proxy: npmjs
    '**':
      access: $all
      publish: $authenticated
      proxy: npmjs
  middlewares:
    audit:
      enabled: true
  log: {type: stdout, format: pretty, level: http}
```

- [ ] **Step 2: Check the render**

Run: `kubectl kustomize kubernetes/apps/verdaccio/verdaccio/app` and `kubectl kustomize kubernetes/apps >/dev/null`
Expected: both exit 0; the first prints a Namespace, HelmRepository and HelmRelease.

- [ ] **Step 3: Commit, open a PR, and merge once approved**

`git commit -m "feat(verdaccio): add in-cluster npm pull-through cache"`

- [ ] **Step 4: Check it is running**

Run: `flux get kustomization verdaccio -n flux-system`, `kubectl -n verdaccio get pods,pvc`
Expected: Ready `True`; pod `Running` with 0 restarts; PVC `Bound`.

- [ ] **Step 5: Check proxying and read-only access**

From a throwaway `curlimages/curl` pod in namespace `buildkite`, with `$R` as the service URL:

- `curl -fsS $R/is-odd` returns JSON whose tarball URLs start with `$R`.
- `curl -s -o /dev/null -w '%{http_code}' -X PUT $R/-/user/org.couchdb.user:probe -H 'content-type: application/json' -d '{"name":"probe","password":"probe-only"}'` prints a 4xx, not 201.
- `curl -s -o /dev/null -w '%{http_code}' -X PUT $R/probe-pkg -H 'content-type: application/json' -d '{}'` prints 401 or 403.

- [ ] **Step 6: Check the cache survives a restart**

Fetch one tarball, run `kubectl -n verdaccio rollout restart deploy/verdaccio`, fetch it again.
Expected: the log shows no uplink request for the second tarball fetch.

---

### Task 2: Point Buildkite jobs at it

**Files:**
- Create: `kubernetes/apps/buildkite/agent-stack-k8s/app/configmap.yaml`
- Modify: `kubernetes/apps/buildkite/agent-stack-k8s/app/kustomization.yaml`
- Modify: `kubernetes/apps/buildkite/agent-stack-k8s/app/helmrelease.yaml` (under `values.config`)

**Interfaces:**
- Consumes: the service URL from Task 1.
- Produces: ConfigMap `package-registry` in namespace `buildkite`.

- [ ] **Step 1: Add the ConfigMap**

One data key: `pnpm_config_registry: http://verdaccio.verdaccio.svc.cluster.local:4873/`.

- [ ] **Step 2: Inject it into command containers**

```yaml
default-command-params:
  envFrom:
    - configMapRef:
        name: package-registry
        optional: true
```

- [ ] **Step 3: Check the render**

Run: `kubectl kustomize kubernetes/apps/buildkite/agent-stack-k8s/app`
Expected: exit 0, with ConfigMap `package-registry` and the `default-command-params` value.

- [ ] **Step 4: Commit, open a PR, and merge once approved**

`git commit -m "feat(buildkite): fetch npm packages through verdaccio"`

- [ ] **Step 5: Compare two builds**

Run the same Paparazzi commit twice (PR 40's branch). Record each job's `pnpm install` time beside build #7's 23 s to 2 min 21 s.
Expected: the Verdaccio log shows the installs' requests; in the second build, tarballs come from storage with no uplink fetch. If the log shows no requests, pnpm 12.27 did not pick up the variable: stop and fix that.

- [ ] **Step 6: Check it held up under load**

Run: `kubectl -n verdaccio get pods`
Expected: 0 restarts.

- [ ] **Step 7: Record the fallback**

Add to `docs/superpowers/specs/2026-12-10-verdaccio-design.md`: to bypass Verdaccio, remove `configmap.yaml` from the Buildkite kustomization; `optional: true` lets new jobs start and use npm directly. Commit.

---

## Fast follow (after Task 2 has run well)

### Task 3: Open it to the LAN

**Files:** Modify `kubernetes/apps/verdaccio/verdaccio/{app/helmrelease.yaml,ks.yaml}`

- [ ] Confirm `192.168.13.20` is free, then set `service.type: LoadBalancer` with annotation `metallb.io/loadBalancerIPs: 192.168.13.20`; add `metallb-config` to `dependsOn`. The in-cluster URL keeps working.
- [ ] User adds an AdGuard DNS rewrite `npm.home.arpa` → `192.168.13.20`.
- [ ] From the Mac: `npm view is-odd version --registry http://npm.home.arpa:4873/` prints a version.

Talos nodes and pods keep using the cluster URL.

### Task 4: GitHub runners

**Files:** Modify `kubernetes/apps/arc-systems/paparazzi-runners/app/helmrelease.yaml`

- [ ] Add env `pnpm_config_registry` (the cluster URL) to the `runner` container.
- [ ] Run one workflow; expected: its package requests appear in the Verdaccio log.

This affects only the jobs on `paparazzi-runners`; the `ubuntu-latest` e2e job cannot reach the cache.
