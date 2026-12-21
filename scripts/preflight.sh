#!/usr/bin/env bash
# The checks CI runs, runnable locally. .github/workflows/check.yml calls the
# same entry points, so this file is the single definition of "what CI checks".
#
# Run `scripts/preflight.sh all` before shipping a batch of changes. It is not
# meant for every small commit: eval of all hosts takes a few minutes.
#
# Usage:
#   preflight.sh all            lint + evaluate every host
#   preflight.sh lint           fmt + shellcheck + wifi-test + deadnix
#   preflight.sh fmt            Nix formatting
#   preflight.sh shellcheck     shellcheck on the listed scripts
#   preflight.sh wifi-test      Wi-Fi powersave policy test
#   preflight.sh deadnix        unused Nix bindings
#   preflight.sh eval [HOST..]  evaluate host closures (derivation only, no
#                               build); no HOST means every nixosConfiguration
#
# `nix build` of the hosts is deliberately not here: CI builds only when
# flake.lock changes, and a local `nixos-rebuild build` covers your own host.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Keep in sync with the shellcheck step's intent in check.yml: this list is
# the single place to extend it.
shell_scripts=(
  modules/core/auto-update.sh
  modules/core/wifi-powersave.sh
  modules/core/wifi-powersave.test.sh
  modules/core/wireguard-dispatcher.sh
  modules/core/wireguard-endpoint.sh
  modules/home/harper-shared-dict.sh
  modules/packages/secure-boot.sh
  scripts/preflight.sh
)

check_fmt() {
  local files
  mapfile -d '' -t files < <(git ls-files -z '*.nix')
  nix fmt -- --check "${files[@]}"
}

check_shellcheck() {
  nix run nixpkgs#shellcheck -- "${shell_scripts[@]}"
}

check_wifi_test() {
  bash modules/core/wifi-powersave.test.sh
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

# Eval stops at the derivation path: proves the config still evaluates and
# realizes nothing.
check_eval() {
  local hosts=("$@") host
  if [ "${#hosts[@]}" -eq 0 ]; then
    mapfile -t hosts < <(nix eval --json .#nixosConfigurations \
      --apply builtins.attrNames | tr -d '[]"' | tr ',' '\n')
  fi
  for host in "${hosts[@]}"; do
    echo "== evaluate $host"
    nix eval ".#nixosConfigurations.${host}.config.system.build.toplevel.drvPath"
  done
}

cmd="${1:-all}"
[ "$#" -gt 0 ] && shift

case "$cmd" in
  all)
    check_lint
    check_eval
    ;;
  lint) check_lint ;;
  fmt) check_fmt ;;
  shellcheck) check_shellcheck ;;
  wifi-test) check_wifi_test ;;
  deadnix) check_deadnix ;;
  eval) check_eval "$@" ;;
  *)
    sed -n '2,/^set -/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
