#!/usr/bin/env bash
# Bump the Dashlane CLI flake input (dcli-bin) to the newest GitHub release.
#
# The versioned URL in flake.nix is the single source of truth for the version
# (modules/packages/dashlane-cli.nix reads it back out of flake.lock). This
# rewrites that URL and re-locks only that input. It does NOT decide whether the
# new release works: upstream has shipped a build that crashes at startup, so
# the caller (CI) must run the dcli smoke test before anything merges.
#
# Usage: scripts/bump-dcli.sh [--check]
#   --check   print current and latest version, change nothing; exit 0 if
#             already up to date, 10 if a newer release exists.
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

# Only touch the URL line; the version appears twice in it (tag and path).
sed -i "s|/releases/download/v${current}/${asset}|/releases/download/v${latest}/${asset}|" flake.nix

# Re-lock just this input; every other input stays where it is.
nix flake update dcli-bin

echo "bumped dcli-bin to $latest (run the dcli smoke test before merging)"
