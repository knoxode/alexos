#!/usr/bin/env bash
# Run every Lua test suite for the Hyprland config, in plain Lua (no Hyprland).
#
#   bash modules/hyprland/tests/run.sh
#
# Needs a Lua 5.4 interpreter: `lua` on PATH, or it falls back to
# `nix shell nixpkgs#lua5_4`. Exit status is non-zero if any suite fails.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../../.." || exit 1

if command -v lua >/dev/null 2>&1; then
  run() { lua "$@"; }
else
  run() { nix shell nixpkgs#lua5_4 --command lua "$@"; }
fi

# Keeps the old log-file writer out of the real state directory.
XDG_STATE_HOME="$(mktemp -d)"
export XDG_STATE_HOME
trap 'rm -rf "$XDG_STATE_HOME"' EXIT

status=0
for suite in core_test ipc_test automation_test layouts_test monitors_test workspaces_plan_test pipeline_test systems_test rules_test \
             autostart_test events_policy_test config_smoke_test hotplug_sim_test; do
  printf '%-26s' "$suite"
  if out=$(run "modules/hyprland/tests/$suite.lua" 2>&1); then
    echo "$out" | tail -1
  else
    echo "FAILED"
    while IFS= read -r line; do printf '    %s\n' "$line"; done <<<"$out"
    status=1
  fi
done
# The Noctalia panel is Luau, not Lua: its logic (noctalia-plugins/hypr-layout/lib)
# is tested on its own, and type-checked strictly.
if command -v luau >/dev/null 2>&1; then
  luau_run() { luau "$@"; }
  luau_check() { luau-analyze "$@"; }
else
  luau_run() { nix shell nixpkgs#luau --command luau "$@"; }
  luau_check() { nix shell nixpkgs#luau --command luau-analyze "$@"; }
fi
printf '%-26s' noctalia_layout_test
if out=$(luau_run modules/hyprland/tests/noctalia_layout_test.luau 2>&1 && luau_check modules/hyprland/noctalia-plugins/hypr-layout/lib/layout.luau 2>&1); then
  echo "$out" | tail -1
else
  echo "FAILED"
  while IFS= read -r line; do printf '    %s\n' "$line"; done <<<"$out"
  status=1
fi
exit $status
