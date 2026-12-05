# The interface is `end0` on the Rockchip SoC (not `eth0` — that name doesn't
# exist and silently disabled any DHCP/route config applied through it).
#
# Renumber 192.168.1.0/24 -> 192.168.13.0/24 (2026-12): .Node.IP is the new
# address; the old one stays as a secondary so the nodes keep talking on-link
# while etcd and the kubelets move over. Drop $legacy once nothing uses it.
{{- $legacy := dict "n1" "192.168.1.234" "n2" "192.168.1.235" "n3" "192.168.1.236" "n4" "192.168.1.233" }}
machine:
  network:
    interfaces:
      - interface: end0
        addresses:
          - {{ .Node.IP }}/24
          - {{ index $legacy .Node.Host }}/24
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
