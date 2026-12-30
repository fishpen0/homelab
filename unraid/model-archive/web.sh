#!/bin/bash
# Install once on Box after the offline inventory has generated a snapshot.
set -euo pipefail
root=/mnt/user/Models/reports/web
ip=$(tailscale ip -4)
[[ "$ip" == 100.88.162.95 ]]
mountpoint -q /mnt/user
test -s "$root/index.html"
test "$(realpath "$root")" = "$root"
docker run --pull never --detach --name model-archive-web \
  --restart unless-stopped --read-only --user 99:100 --cap-drop ALL \
  --security-opt no-new-privileges --pids-limit 64 --memory 128m \
  --publish "$ip:8745:8080" \
  --mount "type=bind,src=$root,dst=/web,readonly" \
  --entrypoint python model-archive:0.3.0-3b5c1c9 serve.py
