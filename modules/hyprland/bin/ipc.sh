usage() {
  cat <<'EOF'
aos hypr ipc <command>

Call a named entry point in the running Hyprland config. This replaces raw
`hyprctl eval '<lua>'` calls: names and arguments are checked, a mistake is
reported here, and every call is logged as ipc.<name>.

  call NAME [ARG...]       run an entry point (silent on success)
  list [--color WHEN]      show the registered entry points and their arguments

Examples:
  aos hypr ipc call ping
  aos hypr ipc call power.source battery
  aos hypr ipc list

Needs a running Hyprland session (hyprctl). The list is what the config
published when it last loaded.
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

die() {
  echo "aos hypr ipc: $1" >&2
  exit "${2:-2}"
}

cmd="${1:-}"

case "$cmd" in
  "" | -h | --help | help)
    usage
    ;;

  call)
    shift
    name="${1:-}"
    [ -n "$name" ] || die "call needs a name (see: aos hypr ipc list)"
    shift
    [[ "$name" =~ ^[a-z][a-z0-9.-]*$ ]] || die "'$name' is not a valid entry point name"

    # One Lua expression: AosIpc('name','arg',...). Arguments are limited to
    # plain characters, so nothing can break out of the quotes.
    lua="AosIpc('$name'"
    for arg in "$@"; do
      [[ "$arg" =~ ^[A-Za-z0-9._:,=@/+-]+$ ]] || die "argument '$arg' has characters that are not allowed"
      lua+=",'$arg'"
    done
    lua+=")"

    command -v hyprctl >/dev/null 2>&1 || die "hyprctl not found: is Hyprland installed for this user?" 1

    if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
      # Outside the session (an ssh shell, say): the newest instance is the running one.
      HYPRLAND_INSTANCE_SIGNATURE="$(find "/run/user/$(id -u)/hypr" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null | sort -rn | sed -n 1p | cut -d' ' -f2)"
      export HYPRLAND_INSTANCE_SIGNATURE
    fi
    [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] || die "no running Hyprland session found" 1

    # hyprctl eval prints `ok`, or `error: <message>` with a non-zero status.
    if out="$(hyprctl eval "$lua" 2>&1)" && [ "$out" = "ok" ]; then
      exit 0
    fi
    die "${out#error: }" 1
    ;;

  list)
    shift
    color=auto
    if [ "${1:-}" = "--color" ]; then
      color="${2:?--color needs auto, always or never}"
    fi
    colour=false
    case "$color" in
      always) colour=true ;;
      never) colour=false ;;
      auto) if [ -z "${NO_COLOR:-}" ] && [ -t 1 ]; then colour=true; fi ;;
      *) die "--color takes auto, always or never" ;;
    esac

    file="$state/ipc.json"
    [ -r "$file" ] || die "no registry at $file: has Hyprland loaded this config?" 1

    # shellcheck disable=SC2016  # jq program, not shell
    jq -r '
      to_entries[]
      | [ .key,
          ((.value.args // [])
            | map(if .choices then "<" + (.choices | join("|")) + ">" else "<" + .name + ">" end)
            | join(" ")),
          .value.description ]
      | @tsv
    ' "$file" | awk -F'\t' -v colour="$colour" '
      function paint(code, s) { return colour == "true" ? "\033[" code "m" s "\033[0m" : s }
      {
        printf "  %s%s%s\n", paint("1", sprintf("%-22s", $1)), paint("36", sprintf("%-18s", $2)), $3
      }
    '
    ;;

  *)
    die "unknown command '$cmd'"
    ;;
esac
