#!/usr/bin/env bash
# Bump the dcli-bin flake input to the latest Dashlane CLI release.
# Does not judge whether the release works; CI runs checks.dcli-smoke for that.
#
# Usage: scripts/bump-dcli.sh [--check]
#   --check   report only; exit 10 if a newer release exists
set -euo pipefail

cd "$(dirname "$0")/.."

repo="Dashlane/dashlane-cli"
asset="dcli-linux-x64"

current=$(sed -n 's|.*/releases/download/v\([0-9][0-9.]*\)/'"$asset"'.*|\1|p' flake.nix | head -n1)
[ -n "$current" ] || { echo "could not find the dcli-bin URL in flake.nix" >&2; exit 1; }

latest=$(gh api "repos/$repo/releases/latest" --jq '.tag_name' | sed 's/^v//')
[ -n "$latest" ] || { echo "could not read the latest release" >&2; exit 1; }

echo "dcli: current=$current latest=$latest"

if [ "$current" = "$latest" ]; then
  echo "already up to date"
  exit 0
fi

if [ "${1:-}" = "--check" ]; then
  exit 10
fi

# The version appears twice in the URL (tag and path).
sed -i "s|/releases/download/v${current}/${asset}|/releases/download/v${latest}/${asset}|" flake.nix

# Re-lock only this input.
nix flake update dcli-bin

echo "bumped dcli-bin to $latest"
