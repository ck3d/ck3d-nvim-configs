#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if command -v nix-update >/dev/null 2>&1; then
  nix_update=(nix-update)
else
  nix_update=(nix run nixpkgs#nix-update --)
fi

for dir in pkgs/*/; do
  [ -d "$dir" ] || continue
  pkg="$(basename "$dir")"
  echo "Updating vimPlugins.$pkg..."
  "${nix_update[@]}" --flake "vimPlugins.$pkg" "$@"
done
