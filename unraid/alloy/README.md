# Alloy on Unraid

Config for the `Grafana-Alloy` container on box. Copy to `/mnt/user/appdata/alloy/config/config.alloy`.

The container (Unraid Docker template) needs, beyond the existing config/data mounts:

| Host | Container | Mode |
|---|---|---|
| `/var/run/docker.sock` | `/var/run/docker.sock` | ro |
| `/proc` | `/host/proc` | ro |
| `/sys` | `/host/sys` | ro |
| `/` | `/host/root` | ro |
| `/var/log` | `/host/var/log` | ro |

Extra parameters (box doesn't use MagicDNS, so pin the tailnet proxies' IPs from `tailscale status`):

```
--add-host=loki.ferret-pound.ts.net:<loki tailnet IP> --add-host=prometheus.ferret-pound.ts.net:<prometheus tailnet IP>
```

Alternatively add AdGuard DNS rewrites for both names. Check with `alloy validate` / the logs after a restart.

## Model archive on Box

The Unix exporter's textfile collector reads only `/host/var/log/model-archive/*.prom` via the existing read-only `/var/log` mount. No additional mount or archive access is needed for this collector. The existing host-root mount on Box was observed as writable with rslave propagation. It is unrelated to this feature and remains unchanged. Prefer read-only on a future template review.

The [maintenance helper](../model-archive/maintenance.sh) mirrors a completed metrics snapshot from the archive into that volatile directory by atomic rename. Its ten-minute restore job exits immediately when a snapshot exists. It also sends one compact event via logger so short jobs are visible even when Docker discovery misses them. Summaries are available in Loki with `{source="unraid",job="syslog",host="box"} |= "model_archive_run"`.

Validate the candidate with `docker exec Grafana-Alloy alloy validate /etc/alloy/config.alloy` before reloading with `docker kill --signal=HUP Grafana-Alloy`. Expect `node_textfile_scrape_error{instance="box"}` to be zero and `model_archive_artifacts{instance="box"}` to match inventory after a scrape. Check the worker and mirror timestamps if the metrics are stale.
