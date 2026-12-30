#!/bin/bash
# Run with bash on Unraid with the locally loaded pilot image.
set -euo pipefail
cd "$(dirname "$0")"
root=/mnt/user/Models
image=${MODEL_ARCHIVE_IMAGE:-model-archive:0.1.0-d320e2e}
mountpoint -q /mnt/user || { echo "Array is not mounted" >&2; exit 1; }
[[ -f "$root/.model-archive" && $(cat "$root/.model-archive") == homelab-model-archive-v1 ]] ||
  { echo "Wrong or absent Models marker" >&2; exit 1; }

run_worker() {
  local network=none
  if [[ $1 == sync ]]; then network=bridge; fi
  docker run --rm --pull never --name model-archive-pilot --network "$network" \
    --read-only --tmpfs /tmp:rw,size=64m,mode=1777 --cap-drop ALL \
    --security-opt no-new-privileges \
    --mount "type=bind,src=$root,dst=/archive" "$image" "$@"
}

case "${1:-}" in
  setup)
    docker image inspect "$image" --format "{{.Id}} {{.Architecture}}"
    run_worker check
    run_worker plan
    ;;
  plan|sync|verify|inventory) run_worker "$1" ;;
  progress) du -sh "$root/.staging" "$root/archive" 2>/dev/null || true ;;
  stop)
    id=$(docker inspect --type container --format '{{.Id}}' model-archive-pilot)
    docker stop "$id"
    # Docker stop may return before --rm releases the name.
    for ((attempt=0; attempt<30; attempt++)); do
      if ! docker inspect --type container "$id" >/dev/null 2>&1; then exit 0; fi
      sleep 1
    done
    echo "Pilot container cleanup still pending" >&2
    exit 1
    ;;
  *) echo "Usage: bash pilot.sh setup|plan|sync|progress|stop|verify|inventory" >&2; exit 2 ;;
esac
