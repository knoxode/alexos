#!/usr/bin/env bash
# Bump modules/packages/snapgene.nix to a newer SnapGene release.
# No API: versions come from the Linux .deb links on the public updates page,
# and only `version` and `sha256` change (the URL derives from the version).
# Stays inside the current major, since a new major can change the licence;
# --major opts in after reading https://www.snapgene.com/updates.
#
# Usage: scripts/bump-snapgene.sh [--check] [--major]
#   --check   report only (but still records the newest major seen);
#             exit 10 if a newer release exists
set -euo pipefail

cd "$(dirname "$0")/.."

nixfile="modules/packages/snapgene.nix"
page="https://www.snapgene.com/updates"

check=0
any_major=0
for arg in "$@"; do
  case "$arg" in
    --check) check=1 ;;
    --major) any_major=1 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

current=$(sed -n 's/^  version = "\([0-9][0-9.]*\)";$/\1/p' "$nixfile")
[ -n "$current" ] || { echo "could not read version from $nixfile" >&2; exit 1; }
current_major=${current%%.*}

versions=$(curl -fsSL --max-time 60 "$page" \
  | grep -o -E 'snapgene_[0-9]+\.[0-9]+\.[0-9]+_linux\.deb' \
  | sed -E 's/^snapgene_([0-9.]+)_linux\.deb$/\1/' \
  | sort -u -V)
# Fail loudly if the page layout changed and nothing matched.
[ -n "$versions" ] || { echo "no SnapGene Linux releases found on $page; has the page changed?" >&2; exit 1; }

if [ "$any_major" = 1 ]; then
  latest=$(printf '%s\n' "$versions" | tail -n1)
else
  latest=$(printf '%s\n' "$versions" | grep -E "^${current_major}\." | tail -n1)
fi
[ -n "$latest" ] || { echo "no release found for major $current_major" >&2; exit 1; }

newest_overall=$(printf '%s\n' "$versions" | tail -n1)

# Record the newest major seen (never lowers it) for the rebuild warning.
tracker="modules/packages/snapgene-latest-major"
seen=$(tr -d '[:space:]' < "$tracker" 2>/dev/null || true)
if [ "${newest_overall%%.*}" -gt "${seen:-0}" ]; then
  echo "${newest_overall%%.*}" > "$tracker"
  echo "recorded newest major ${newest_overall%%.*} in $tracker"
fi
echo "snapgene: current=$current latest=$latest newest-on-page=$newest_overall"
if [ "${newest_overall%%.*}" != "$current_major" ] && [ "$any_major" = 0 ]; then
  msg="SnapGene ${newest_overall%%.*} is out (packaged: $current). Read https://www.snapgene.com/updates, then rerun with --major."
  echo "note: $msg"
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::notice title=New SnapGene major::$msg"
fi

if [ "$current" = "$latest" ]; then
  echo "already up to date"
  exit 0
fi
[ "$check" = 0 ] || exit 10

major=${latest%%.*}
major_minor=${latest%.*}
url="https://cdn.snapgene.com/downloads/SnapGene/${major}.x/${major_minor}/${latest}/snapgene_${latest}_linux.deb"

# The page can list a release before the CDN serves it; confirm before hashing.
code=$(curl -s -o /dev/null -I -w '%{http_code}' --max-time 30 "$url")
[ "$code" = 200 ] || { echo "CDN returned $code for $url" >&2; exit 1; }

sri=$(nix store prefetch-file --json --hash-type sha256 "$url" | jq -r '.hash')
# snapgene.nix stores the legacy base32 form; keep that format.
sha=$(nix hash convert --hash-algo sha256 --to nix32 "$sri")

sed -i "s|^  version = \"${current}\";\$|  version = \"${latest}\";|" "$nixfile"
sed -i "s|^  sha256 = \"[^\"]*\";\$|  sha256 = \"${sha}\";|" "$nixfile"

echo "bumped snapgene $current -> $latest"
echo "build it before merging: nix build .#nixosConfigurations.<host>.config.system.build.toplevel"
