#!/bin/sh
# Fails on any secret committed in plaintext. Run from the repo root.
set -eu
fail=0
bad() { echo "$1: $2" >&2; fail=1; }

# Assigned first so that set -e sees a git failure.
files=$(git ls-files 'kubernetes/*.yaml' 'kubernetes/*.yml' 'kubernetes/*.json' \
  'talos/*.yaml' 'talos/*.yml' 'talos/*.json')
[ -n "$files" ] || { echo "no files to check" >&2; exit 1; }
set -f
IFS='
'
# Every value in a SOPS file, outside SOPS's own metadata.
values='del(.sops) | .. | select(tag != "!!map" and tag != "!!seq")'

for f in $files; do
  case "$f" in
    *.sops.yaml | *.sops.yml | *.sops.json)
      mac=$(yq -o yaml '.sops.mac // "MISSING"' "$f") || { bad "$f" "unreadable"; continue; }
      ! echo "$mac" | grep -qx MISSING || bad "$f" "no SOPS metadata"
      plain=$(yq -o yaml "$values | select(. != \"\" and (test(\"^ENC\\[\") | not)) | path | join(\".\")" "$f") ||
        { bad "$f" "unreadable"; continue; }
      [ -z "$plain" ] || bad "$f" "plaintext values: $(echo $plain)"
      ;;
    *)
      # Top-level objects and List items only: valuesFrom and the like name a
      # Secret without being one.
      kinds=$(yq -o yaml 'select(tag == "!!map") | (.kind, .items[]?.kind)' "$f") || { bad "$f" "unreadable"; continue; }
      ! echo "$kinds" | grep -qx Secret || bad "$f" "Secret outside a *.sops.yaml file"
      ;;
  esac
done

[ "$fail" -eq 0 ] && echo "secrets check OK"
exit "$fail"
