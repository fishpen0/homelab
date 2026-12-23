#!/bin/sh
# Renders every Flux Kustomization and HelmRelease. Works on a copy, so the
# encrypted files in the checkout are never touched. Run from the repo root.
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
kube_version=$(yq '.kubernetesVersion' talos/topf.yaml)
cp -R kubernetes "$work/"
git init -q "$work" # flate finds the repo root through git

# flate can't read SOPS files that encrypt apiVersion and kind.
for f in $(cd "$work" && find kubernetes -name '*.sops.yaml'); do
  name=$(echo "${f%.sops.yaml}" | tr '/_.' '---')
  printf 'apiVersion: v1\nkind: Secret\nmetadata:\n  name: %s\n  namespace: default\n' "$name" > "$work/$f"
done

cd "$work"
flate test all -p ./kubernetes --kube-version "${kube_version#v}" --no-progress
