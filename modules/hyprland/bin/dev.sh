# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr dev <command>

Development tools for working on the Hyprland config from an alexos checkout.
The checkout is $ALEXOS_REPO, else the git repository you are in, else ~/alexos.

  relink on [LUA_DIR]   run a checkout's Lua: ~/.config/hypr becomes a link to it
  relink off            go back to the system's config
  relink status
  test lua              run the plain-Lua test suites (no Hyprland needed)
  test headless         headless-monitor test in the running session
EOF
}

repo="${ALEXOS_REPO:-}"
if [ -z "$repo" ]; then
  repo="$(git rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$repo" ] || [ ! -d "$repo/modules/hyprland" ]; then
  repo="$HOME/alexos"
fi

export HYPR_LUA_SRC="$repo/modules/hyprland/lua"

sub="${1:-}"

case "$sub" in
  "" | -h | --help | help)
    usage
    ;;
  relink)
    shift
    exec aos-hypr-dev-relink "$@"
    ;;
  test)
    shift
    case "${1:-}" in
      lua)
        [ -f "$repo/modules/hyprland/tests/run.sh" ] || { echo "no tests in $repo" >&2; exit 1; }
        exec bash "$repo/modules/hyprland/tests/run.sh"
        ;;
      headless)
        exec aos-hypr-dev-workspace-test
        ;;
      *)
        echo "aos hypr dev test: expected 'lua' or 'headless'" >&2
        exit 2
        ;;
    esac
    ;;
  *)
    echo "aos hypr dev: unknown command '$sub'" >&2
    usage >&2
    exit 2
    ;;
esac
