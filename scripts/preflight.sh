#!/usr/bin/env bash
# The checks CI runs, runnable locally. .github/workflows/check.yml calls the
# same entry points, so this file is the single definition of "what CI checks".
#
# Run `scripts/preflight.sh all` before shipping a batch of changes. It is not
# meant for every small commit: eval of all hosts takes a few minutes.
#
# Usage:
#   preflight.sh all            lint + lock + hyprland tests + evaluate every host
#   preflight.sh lint           fmt + shellcheck + wifi-test + deadnix
#   preflight.sh fmt            Nix formatting
#   preflight.sh shellcheck     shellcheck on every tracked shell script
#   preflight.sh wifi-test      Wi-Fi powersave policy test
#   preflight.sh deadnix        unused Nix bindings
#   preflight.sh lock           flake.lock matches flake.nix (no rewrite)
#   preflight.sh pins           pins.toml matches the rev-fixed flake inputs
#   preflight.sh hyprland       Lua/Luau test suites of modules/hyprland
#   preflight.sh eval [HOST..]  evaluate host closures (derivation only, no
#                               build); no HOST means every nixosConfiguration
#
# `nix build` of the hosts is deliberately not here: CI builds only when
# flake.lock changes, and a local `nixos-rebuild build` covers your own host.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

check_fmt() {
  local files
  mapfile -d '' -t files < <(git ls-files -z '*.nix')
  nix fmt -- --check "${files[@]}"
}

# Every tracked bash script, so new ones are covered without editing a list.
# Excluded: modules/desktop/grim/config/ (vendored third-party scripts) and zsh (unsupported).
# A sourced fragment without a shebang needs a shell=bash directive comment.
check_shellcheck() {
  local files
  mapfile -d '' -t files < <(git ls-files -z '*.sh' '*.bash' ':!:modules/desktop/grim/config/**')
  nix run nixpkgs#shellcheck -- "${files[@]}"
}

check_wifi_test() {
  bash modules/network/wifi-powersave.test.sh
}

check_deadnix() {
  nix run nixpkgs#deadnix -- --fail .
}

check_lint() {
  check_fmt
  check_shellcheck
  check_wifi_test
  check_deadnix
}

# The lock must already match flake.nix. Without this, Nix quietly rewrites
# flake.lock in the CI checkout, so a stale lock passes and only fails on a
# host's next rebuild.
check_lock() {
  nix flake metadata --no-update-lock-file >/dev/null
}

check_pins() {
  bash scripts/pins.sh check
}

# The Hyprland module's own suites (plain Lua, Luau, zsh completion). Skipped
# where the module has no tests yet.
check_hyprland() {
  local runner=modules/hyprland/tests/run.sh
  if [ ! -f "$runner" ]; then
    echo "no $runner; skipping"
    return 0
  fi
  bash "$runner"
}

# Eval stops at the derivation path: proves the config still evaluates and
# realizes nothing.
check_eval() {
  local hosts=("$@") host options=()
  # CI has no access to the private nixstead input: see docs/operations/ci.md.
  if [ -n "${CI:-}" ]; then
    options=(--override-input nixstead "path:$PWD/.github/nixstead")
  fi
  if [ "${#hosts[@]}" -eq 0 ]; then
    mapfile -t hosts < <(nix eval --json .#nixosConfigurations \
      --apply builtins.attrNames | tr -d '[]"' | tr ',' '\n')
  fi
  for host in "${hosts[@]}"; do
    echo "== evaluate $host"
    nix eval --no-update-lock-file "${options[@]}" \
      ".#nixosConfigurations.${host}.config.system.build.toplevel.drvPath"
  done
}

cmd="${1:-all}"
[ "$#" -gt 0 ] && shift

case "$cmd" in
  all)
    check_lint
    check_lock
    check_pins
    check_hyprland
    check_eval
    ;;
  pins) check_pins ;;
  lint) check_lint ;;
  fmt) check_fmt ;;
  shellcheck) check_shellcheck ;;
  wifi-test) check_wifi_test ;;
  deadnix) check_deadnix ;;
  lock) check_lock ;;
  hyprland) check_hyprland ;;
  eval) check_eval "$@" ;;
  *)
    sed -n '2,/^set -/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
