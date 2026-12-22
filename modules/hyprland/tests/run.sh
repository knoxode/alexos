#!/usr/bin/env bash
# Run every Lua test suite for the Hyprland config, in plain Lua (no Hyprland).
#
#   bash modules/hyprland/tests/run.sh
#
# Needs a Lua 5.4 interpreter: `lua` on PATH, or it falls back to
# `nix shell nixpkgs#lua5_4`. Exit status is non-zero if any suite fails.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../../.."

if command -v lua >/dev/null 2>&1; then
  run() { lua "$@"; }
else
  run() { nix shell nixpkgs#lua5_4 --command lua "$@"; }
fi

# Keeps the old log-file writer out of the real state directory.
export XDG_STATE_HOME="$(mktemp -d)"
trap 'rm -rf "$XDG_STATE_HOME"' EXIT

status=0
for suite in core_test ipc_test automation_test layouts_test monitors_test workspaces_plan_test pipeline_test systems_test rules_test \
             autostart_test events_policy_test config_smoke_test hotplug_sim_test; do
  printf '%-26s' "$suite"
  if out=$(run "modules/hyprland/tests/$suite.lua" 2>&1); then
    echo "$out" | tail -1
  else
    echo "FAILED"
    echo "$out" | sed 's/^/    /'
    status=1
  fi
done
exit $status
