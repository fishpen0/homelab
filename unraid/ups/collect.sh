#!/bin/bash
# Read the active daemon only. Never open USB or run a UPS command.
set -euo pipefail
export LC_ALL=C
dir=${UPS_METRICS_DIR:-/var/log/ups}
install -d -m 0755 "$dir"
tmp=$(mktemp "$dir/.snapshot.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
case "${1:-apcupsd}" in
  apcupsd) reader=(apcaccess status localhost:3551) ;;
  nut) reader=(upsc "${2:-ups@localhost}") ;;
  *) echo "Usage: $0 apcupsd | nut [name@host]" >&2; exit 2 ;;
esac
status=0
if output=$(timeout 10 "${reader[@]}"); then
  printf '%s\n' "$output" | awk -F ': *' '
    {gsub(/ +$/, "", $1); v[$1]=$2}
    function metric(name, x, multiplier) {
      if (x ~ /^[0-9]+([.][0-9]+)?( |$)/) print "ups_" name, x * multiplier
    }
    END {
      s=v["STATUS"] v["ups.status"]
      if (s !~ /(^| )(ONLINE|ONBATT|OL|OB)( |$)/ || s ~ /COMMLOST/) exit 1
      print "ups_on_battery", (s ~ /(^| )(OB|ONBATT)( |$)/ ? 1 : 0)
      metric("charge_percent",v["BCHARGE"] v["battery.charge"],1)
      metric("runtime_seconds",v["TIMELEFT"],60)
      metric("runtime_seconds",v["battery.runtime"],1)
      metric("input_volts",v["LINEV"] v["input.voltage"],1)
      metric("battery_volts",v["BATTV"] v["battery.voltage"],1)
      load=v["LOADPCT"] v["ups.load"]
      metric("load_percent",load,1)
      # Box APC BR1500MS2 is rated for 900 W. This is not wall power.
      metric("estimated_output_watts",load,9)
    }' > "$tmp" || status=1
else
  status=1
fi
if ((status)); then
  echo 'ups_read_success 0' > "$tmp"
else
  echo 'ups_read_success 1' >> "$tmp"
fi
echo "ups_poll_timestamp_seconds $(date +%s)" >> "$tmp"
chmod 0644 "$tmp"
mv -f "$tmp" "$dir/ups.prom"
exit "$status"
