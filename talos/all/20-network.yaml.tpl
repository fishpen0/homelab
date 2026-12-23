# The interface is `end0` on the Rockchip SoC (not `eth0` — that name doesn't
# exist and silently disabled any DHCP/route config applied through it).
# House LAN 192.168.13.0/24 behind a UniFi Dream Router (.1). Node IPs
# .11-.14 and the VIP .10 sit below the UDR's DHCP pool (.100-.250).
machine:
  network:
    interfaces:
      - interface: end0
        addresses:
          - {{ .Node.IP }}/24
{{- if eq .Node.Role "control-plane" }}
        vip:
          ip: 192.168.13.10
{{- end }}
        routes:
          - network: 0.0.0.0/0
            gateway: 192.168.13.1
---
apiVersion: v1alpha1
kind: ResolverConfig
nameservers:
  # AdGuard on Unraid.
  - address: 192.168.13.42
