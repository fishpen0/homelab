# The interface is `end0` on the Rockchip SoC (not `eth0` — that name doesn't
# exist and silently disabled any DHCP/route config applied through it).
machine:
  network:
    interfaces:
      - interface: end0
        addresses:
          - {{ .Node.IP }}/24
{{- if eq .Node.Role "control-plane" }}
        vip:
          ip: 192.168.1.10
{{- end }}
        routes:
          - network: 0.0.0.0/0
            gateway: 192.168.1.254
---
apiVersion: v1alpha1
kind: ResolverConfig
nameservers:
  # AdGuard on Unraid, on the house LAN (192.168.13.0/24). The nodes still sit on
  # the UDR's legacy 192.168.1.0/24 network and reach it via the UDR.
  - address: 192.168.13.42
