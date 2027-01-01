# APC monitoring on Box

The BR1500MS2 has one USB owner. Choose either Unraid's APC UPS Daemon
or the NUT plugin. Never run both USB drivers. Neither the collector nor
Grafana issues UPS control commands. Review the daemon's own shutdown
policy separately before starting it. Unraid's stock APC configuration
on Box has active thresholds once enabled.

## Installed on Box

NUT v3 (nut3 2026.12.18.1) runs standalone with ups@127.0.0.1.
SHUTDOWN=none disables the plugin timer. The managed upsmon custom
directive MINSUPPLIES 0 prevents automatic low-battery shutdown.
UPSKILL and commands are disabled. Revisit both shutdown settings before
relying on outage protection. The initial settings are in the plugin's
backup/pre-monitor.cfg on Box. Keep that file private.

The minute job lives in /boot/config/plugins/dynamix/ups-metrics.cron
because update_cron only scans dynamix and installed plugin directories.
It invokes collect.sh nut ups@127.0.0.1. Alloy's previous configuration
is saved beside config.alloy as config.before-ups.

[Box · APC UPS](https://grafana.ferret-pound.ts.net/d/box-ups/box-apc-ups)
uses Prometheus job unraid/ups. The dashboard was created directly in
observability. Keep the manifest in Git for Flux reconciliation.

## Metrics

Copy collect.sh to /boot/config/plugins/ups-metrics/collect.sh on Box.
With the chosen daemon already running, test one read and inspect
/var/log/ups/ups.prom. Schedule exactly one of these lines every minute
using Unraid's persistent cron mechanism (replace ups with the configured
NUT name). Ensure cron can find apcaccess or upsc.

    * * * * * /bin/bash /boot/config/plugins/ups-metrics/collect.sh apcupsd
    * * * * * /bin/bash /boot/config/plugins/ups-metrics/collect.sh nut ups@localhost

Use the [Alloy deployment instructions](../alloy/README.md) after the
first poll. Check ups_read_success equals 1 and the poll timestamp
advances before relying on the Box · APC UPS dashboard. A failed read
replaces the snapshot. A stopped cron job ages out after 130 seconds
in the dashboard. The 9 watts per percentage point conversion applies
only to this 900 W model. The estimate excludes UPS losses and charging.

## Home Assistant Core

Box is 192.168.13.30. Home Assistant Core is 192.168.13.40 on a separate
Docker LAN address. Verify connectivity from Core, since Docker can
isolate the host from its own LAN containers. Limit status access to
trusted clients. Avoid exposing either port to the internet.

Under Settings → Devices & services add [APC UPS Daemon](https://www.home-assistant.io/integrations/apcupsd/)
on TCP 3551 or [NUT](https://www.home-assistant.io/integrations/nut/)
on TCP 3493. Omit control credentials. Enable the load percentage entity.
Prefer measured real output watts if available. Otherwise create a
Template helper with device class Power, state class Measurement, unit W.
Replace the example entity with the selected integration's actual load
entity. This template returns no measurement when the source is unavailable.

    {% set load = states('sensor.example_ups_load') %}
    {{ (load | float * 9) if is_number(load) else none }}

Create an Integral helper from that power sensor using left sums, hours,
kilo prefix and a maximum sub-interval of five minutes. In Energy →
Individual devices add the kWh helper and W sensor together as Homelab UPS.
Avoid adding this downstream load to grid import. Group any separately
metered downstream equipment under the UPS to prevent double counting.
For cost, use the actual existing tariff on incremental kWh, especially if
prices vary over time. Check for gaps in telemetry before using estimates.
