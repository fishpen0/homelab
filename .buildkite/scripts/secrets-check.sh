#!/bin/sh
# Fails on any secret committed in plaintext. Run from the repo root.
set -eu
fail=0
bad() { echo "$1: $2" >&2; fail=1; }

for f in $(git ls-files 'kubernetes/*.yaml' 'talos/*.yaml'); do
  case "$f" in
    *.sops.yaml)
      ! yq '.sops.mac // "MISSING"' "$f" | grep -qx MISSING || bad "$f" "no SOPS metadata"
      case "$f" in
        talos/*) values='del(.sops) | .. | select(tag != "!!map" and tag != "!!seq")' ;;
        *) values='(.data, .stringData) | select(. != null) | .[]' ;;
      esac
      plain=$(yq "$values | select(. != \"\" and (test(\"^ENC\\[\") | not)) | path | join(\".\")" "$f")
      [ -z "$plain" ] || bad "$f" "plaintext values: $(echo $plain)"
      ;;
    *)
      ! yq '.kind' "$f" | grep -qx Secret || bad "$f" "Secret outside a *.sops.yaml file"
      ;;
  esac
done

[ "$fail" -eq 0 ] && echo "secrets check OK"
exit "$fail"
