#!/bin/bash
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
image=model-archive:0.4.0-7c74384
root=/mnt/user/Models
job=${1:-maintain}
network=bridge
mount="type=bind,src=$root,dst=/archive"
metrics=/var/log/model-archive
publish_metrics() {
  local src="$root/reports/metrics/model_archive.prom" tmp
  test -f "$src" && test ! -L "$src" || return 1
  install -d -m 0755 "$metrics" || return 1
  tmp=$(mktemp "$metrics/.snapshot.XXXXXXXX") || return 1
  install -m 0644 "$src" "$tmp" && mv -f "$tmp" "$metrics/model_archive.prom"
}
case "$job" in
  restore-metrics)
    # /var/log is volatile. Do not touch the array when a snapshot is present.
    test ! -s "$metrics/model_archive.prom" || exit 0
    mountpoint -q /mnt/user && test -f "$root/.model-archive" && publish_metrics
    exit ;;
  maintain) ;;
  plan) network=none; mount+=,readonly ;;
  verify|inventory) network=none ;;
  *) echo 'Expected maintain, plan, verify, inventory or restore-metrics' >&2; exit 2 ;;
esac
trap 'rc=$?; if ((rc)); then logger -t model-archive "$job failed ($rc), check archive reports"; fi' EXIT
mountpoint -q /mnt/user
test -f "$root/.model-archive"
run_worker() {
  docker run --pull never --rm --name model-archive-maintenance \
  --network "$network" --read-only --tmpfs /tmp:rw,size=64m,mode=1777 \
  --cap-drop ALL --security-opt no-new-privileges \
  --mount "$mount" "$image" "$job" "$@"
}
if [[ "$job" == plan ]]; then
  run_worker
  exit
fi
# Docker discovery can miss a short run. Relay only the compact event via syslog.
rc=0
event=$(run_worker --summary) || rc=$?
if [[ "$event" == '{"event":"model_archive_run",'* ]]; then
  printf '%s\n' "$event"
  logger -t model-archive -- "$event" || true
  publish_metrics || logger -t model-archive "metrics copy failed" || true
fi
exit "$rc"
