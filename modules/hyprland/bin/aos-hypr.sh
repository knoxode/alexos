# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr: tools for the alexos Hyprland config

  status    is the config healthy right now? (read-only)
  monitor   where monitors sit, their mode and scale, saved per combination
  sun       today's sunrise and sunset, which the brightness window follows
  logs      read and follow the operation log
  debug     choose what the config logs, or dry-runs
  explain   show the last plan an operation made, and what happened to it
  ipc       call named entry points in the running config (Noctalia hooks, scripts)
  dev       development tools (relink, test); installed per user

Run `aos hypr <command> --help` for details.
EOF
}

sub="${1:-}"

case "$sub" in
  "" | -h | --help | help)
    usage
    ;;
  status | monitor | sun | logs | debug | explain | ipc)
    shift
    exec "aos-hypr-$sub" "$@"
    ;;
  dev)
    shift
    if ! command -v aos-hypr-dev >/dev/null 2>&1; then
      echo "aos hypr dev: not installed for this user" >&2
      echo "  add the user to alexos.hyprland.tools.dev.users" >&2
      exit 1
    fi
    exec aos-hypr-dev "$@"
    ;;
  *)
    echo "aos hypr: unknown command '$sub'" >&2
    usage >&2
    exit 2
    ;;
esac
