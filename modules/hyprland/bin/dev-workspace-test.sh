#!/usr/bin/env bash
# Workspace behaviour test for the Hyprland Lua config, using a headless monitor
# in place of the HDMI port (no NVIDIA card involved). Runs unattended.
#
#   aos hypr dev test headless    # exit 0 = all pass; log in $XDG_STATE_HOME/hypr-test
#
# Expectations (nomad policy: primary = internal eDP-1, dynamic_monitors):
#   1 monitor : workspace rules 1-10 -> eDP-1; SUPER+0..9 each bound once
#   2 monitors: rules 1-5 -> eDP-1, 6-10 -> external; only SUPER+1..5 bound,
#               twice each (N+5 on the other monitor, then N)
#   back to 1 : exactly the 1-monitor state again, active workspace valid
set -u
if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
  # The newest instance directory is the running session.
  HYPRLAND_INSTANCE_SIGNATURE="$(find "/run/user/$(id -u)/hypr" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' | sort -rn | sed -n 1p | cut -d' ' -f2)"
fi
export HYPRLAND_INSTANCE_SIGNATURE
OUT=headless-test
dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-test"; mkdir -p "$dir"
log="$dir/$(date +%Y%m%d-%H%M%S).log"
pass=0; fail=0
say() { echo "$*" | tee -a "$log"; }
check() { # name expected actual
  if [ "$2" = "$3" ]; then pass=$((pass+1)); say "  PASS $1"; else fail=$((fail+1)); say "  FAIL $1
       expected: $2
       actual:   $3"; fi
}
mons()  { hyprctl monitors -j | jq -r '[.[].name] | sort | join(",")'; }
rules() { hyprctl workspacerules -j | jq -r --arg m "$1" '[.[] | select(.monitor==$m) | .workspaceString|tonumber] | sort | join(",")'; }
binds() { hyprctl binds -j | jq -r '[.[] | select(.modmask==64 and (.dispatcher|test("focus")) and (.key|test("^[0-9]$")))] | group_by(.key) | map("\(.[0].key):\(length)") | join(",")'; }
active_ws() { hyprctl monitors -j | jq -r --arg m "$1" '.[] | select(.name==$m) | .activeWorkspace.name'; }
# wait until "$@" (a command) prints the wanted value, up to 6 s; echo seconds taken
settle() { local want="$1"; shift; local t=0; while [ $t -lt 60 ]; do [ "$("$@")" = "$want" ] && { echo "$t"; return 0; }; sleep 0.1; t=$((t+1)); done; echo "never"; return 1; }
cleanup() { hyprctl output remove "$OUT" >/dev/null 2>&1; }
trap cleanup EXIT

SINGLE_BINDS="0:1,1:1,2:1,3:1,4:1,5:1,6:1,7:1,8:1,9:1"
PAIRED_BINDS="1:2,2:2,3:2,4:2,5:2"

say "# hypr workspace test $(date -Is)  config: $(readlink ~/.config/hypr/hyprland.lua)"
say "== 0. baseline (laptop screen only)"
check "one monitor: eDP-1" "eDP-1" "$(mons)"
check "rules 1-10 on eDP-1" "1,2,3,4,5,6,7,8,9,10" "$(rules eDP-1)"
check "binds 0-9 once each" "$SINGLE_BINDS" "$(binds)"
start_ws="$(active_ws eDP-1)"; say "  (active workspace: $start_ws)"

say "== 1. plug in: create headless monitor"
hyprctl output create headless "$OUT" >>"$log" 2>&1
t=$(settle "eDP-1,$OUT" mons); say "  monitor appeared after ${t}x0.1s"
sleep 1.5
check "two monitors" "eDP-1,$OUT" "$(mons)"
check "rules 1-5 on eDP-1" "1,2,3,4,5" "$(rules eDP-1)"
check "rules 6-10 on external" "6,7,8,9,10" "$(rules "$OUT")"
check "paired binds only (keys 1-5, two each)" "$PAIRED_BINDS" "$(binds)"
w1="$(active_ws eDP-1)"; w2="$(active_ws "$OUT")"
case "$w1" in 1|2|3|4|5) ok=in-range;; *) ok="$w1";; esac
check "eDP-1 active workspace in 1-5" "in-range" "$ok"
case "$w2" in 6|7|8|9|10) ok=in-range;; *) ok="$w2";; esac
check "external active workspace in 6-10" "in-range" "$ok"

say "== 2. unplug: remove headless monitor"
hyprctl output remove "$OUT" >>"$log" 2>&1
t=$(settle "eDP-1" mons); say "  monitor gone after ${t}x0.1s"
t=$(settle "$SINGLE_BINDS" binds); say "  single-monitor binds restored after: ${t}x0.1s (never = the 1-5/1-10 bug)"
sleep 1
check "one monitor again" "eDP-1" "$(mons)"
check "rules 1-10 back on eDP-1" "1,2,3,4,5,6,7,8,9,10" "$(rules eDP-1)"
check "binds 0-9 once each again" "$SINGLE_BINDS" "$(binds)"
w="$(active_ws eDP-1)"
case "$w" in 1|2|3|4|5|6|7|8|9|10) ok=valid;; *) ok="$w";; esac
check "eDP-1 active workspace valid" "valid" "$ok"
check "back on the starting workspace" "$start_ws" "$w"

say "== 3. second cycle (checks the binds do not leak)"
hyprctl output create headless "$OUT" >>"$log" 2>&1; settle "eDP-1,$OUT" mons >/dev/null; sleep 1.5
check "paired binds, no duplicates" "$PAIRED_BINDS" "$(binds)"
hyprctl output remove "$OUT" >>"$log" 2>&1; settle "eDP-1" mons >/dev/null; settle "$SINGLE_BINDS" binds >/dev/null; sleep 1
check "single binds, no duplicates" "$SINGLE_BINDS" "$(binds)"

say "== 4. unplug while looking at the external monitor (focused, workspace 7)"
hyprctl output create headless "$OUT" >>"$log" 2>&1; settle "eDP-1,$OUT" mons >/dev/null; sleep 1.5
hyprctl eval 'hl.dispatch(hl.dsp.focus({ workspace = 7 }))' >>"$log" 2>&1; sleep 0.5
check "external is focused on workspace 7" "$OUT:7" "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | "\(.name):\(.activeWorkspace.name)"')"
hyprctl output remove "$OUT" >>"$log" 2>&1; settle "eDP-1" mons >/dev/null; settle "$SINGLE_BINDS" binds >/dev/null; sleep 1
check "one monitor" "eDP-1" "$(mons)"
check "eDP-1 is focused" "eDP-1" "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')"
check "binds 0-9 once each" "$SINGLE_BINDS" "$(binds)"
check "back on the starting workspace" "$start_ws" "$(active_ws eDP-1)"

say "== result: $pass passed, $fail failed  (log: $log)"
[ "$fail" = 0 ]
