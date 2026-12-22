#!/usr/bin/env bash
# Pinned flake inputs: validate pins.toml against flake.lock, and report how
# old each pin is and how far upstream has moved on.
#
#   pins.sh check                    pins.toml and the rev-fixed inputs agree
#   pins.sh report [--json]          one line (or a JSON array) per pin
#
# Both take --ref <git ref> to read pins.toml and flake.lock from that ref
# instead of the working tree (used by the weekly reminder, which reads
# origin/main). `report` calls the GitHub API through gh for the drift.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

ref=""
json=false
cmd="${1:-}"
[ "$#" -gt 0 ] && shift
while [ "$#" -gt 0 ]; do
  case "$1" in
    --ref) ref="${2:?--ref needs a value}"; shift 2 ;;
    --json) json=true; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

read_file() {
  if [ -n "$ref" ]; then git show "$ref:$1"; else cat "$1"; fi
}

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

load() {
  read_file flake.lock > "$scratch/flake.lock"
  read_file pins.toml > "$scratch/pins.toml"
  nix eval --json --impure --expr \
    "builtins.fromTOML (builtins.readFile $scratch/pins.toml)" > "$scratch/pins.json"
}

# Root inputs that flake.nix fixes to a rev, e.g. github:owner/repo/<rev>.
fixed_inputs() {
  jq -r '. as $l | .nodes.root.inputs | to_entries[]
    | select(.value | type == "string")
    | select($l.nodes[.value].original.rev != null) | .key' "$scratch/flake.lock"
}

check() {
  local failed=0 name input
  for name in $(jq -r 'keys[]' "$scratch/pins.json"); do
    input="$name"
    for field in reason revert_when since; do
      if ! jq -e --arg n "$name" --arg f "$field" '.[$n][$f] | type == "string" and . != ""' \
        "$scratch/pins.json" > /dev/null; then
        echo "pins.toml: [$name] is missing '$field'"; failed=1
      fi
    done
    if ! date -d "$(jq -r --arg n "$name" '.[$n].since // ""' "$scratch/pins.json")" > /dev/null 2>&1; then
      echo "pins.toml: [$name] since is not a date (YYYY-MM-DD)"; failed=1
    fi
    if ! fixed_inputs | grep -qx "$input"; then
      echo "pins.toml: [$name] has no input fixed to a rev in flake.nix"; failed=1
    fi
  done
  for input in $(fixed_inputs); do
    if ! jq -e --arg n "$input" 'has($n)' "$scratch/pins.json" > /dev/null; then
      echo "flake.nix: input '$input' is fixed to a rev but has no entry in pins.toml"; failed=1
    fi
  done
  [ "$failed" -eq 0 ] && echo "pins ok: $(jq 'length' "$scratch/pins.json") pinned"
  return "$failed"
}

report() {
  local name node rev owner repo track since age behind rows="[]"
  for name in $(jq -r 'keys[]' "$scratch/pins.json"); do
    node="$(jq -r --arg n "$name" '.nodes.root.inputs[$n] // ""' "$scratch/flake.lock")"
    rev="$(jq -r --arg n "$node" '.nodes[$n].locked.rev // ""' "$scratch/flake.lock")"
    owner="$(jq -r --arg n "$node" '.nodes[$n].locked.owner // ""' "$scratch/flake.lock")"
    repo="$(jq -r --arg n "$node" '.nodes[$n].locked.repo // ""' "$scratch/flake.lock")"
    track="$(jq -r --arg n "$name" '.[$n].track // ""' "$scratch/pins.json")"
    since="$(jq -r --arg n "$name" '.[$n].since // ""' "$scratch/pins.json")"
    age="$(( ($(date +%s) - $(date -d "$since" +%s)) / 86400 ))"
    behind=null
    if [ -n "$rev" ] && [ -n "$owner" ] && [ -n "$track" ]; then
      behind="$(gh api "repos/$owner/$repo/compare/$rev...$track" --jq .ahead_by 2> /dev/null || echo null)"
    fi
    rows="$(jq --arg n "$name" --arg rev "$rev" --arg repo "$owner/$repo" --arg track "$track" \
      --argjson age "$age" --argjson behind "$behind" --slurpfile p "$scratch/pins.json" \
      '. + [{name: $n, repo: $repo, rev: $rev, track: $track, age_days: $age, behind: $behind,
             reason: $p[0][$n].reason, revert_when: $p[0][$n].revert_when, since: $p[0][$n].since}]' \
      <<< "$rows")"
  done
  if [ "$json" = true ]; then
    echo "$rows"
  elif [ "$(jq length <<< "$rows")" -eq 0 ]; then
    echo "No pinned inputs."
  else
    jq -r '.[] | "\(.name): pinned \(.age_days) days, " +
      (if .behind == null then "upstream drift unknown" else "\(.behind) commits behind \(.track)" end) +
      "\n  why: \(.reason)\n  revert when: \(.revert_when)"' <<< "$rows"
  fi
}

case "$cmd" in
  check) load; check ;;
  report) load; report ;;
  *) sed -n '2,/^set -/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
