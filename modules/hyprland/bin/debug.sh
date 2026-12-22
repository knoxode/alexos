usage() {
  cat <<'EOF'
aos hypr debug [command]

Choose what the Hyprland config logs, or dry-runs. The rules live in
~/.local/state/hypr/debug, which the config re-reads at every event, so a
change applies on the next one. Nothing here survives a wiped state directory,
by design.

  list                        show the rules (default)
  set GLOB WORD...            replace the rule for GLOB with these words
  unset GLOB                  remove the rule for GLOB
  clear                       remove every rule

Words: a level (off error warn info debug trace), dryrun, live, skip=KIND[,KIND].
A rule on an operation covers everything beneath it; a deeper rule wins.

Examples:
  aos hypr debug set 'workspaces.*' debug
  aos hypr debug set workspaces.apply debug dryrun
  aos hypr debug unset workspaces.apply
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
file="$state/debug"

die() {
  echo "aos hypr debug: $*" >&2
  exit 2
}

valid_word() {
  case "$1" in
    off | error | warn | info | debug | trace | dryrun | live) return 0 ;;
    skip=?*) return 0 ;;
    *) return 1 ;;
  esac
}

# Rewrite the file without any rule for $1, via a temp file in the same
# directory so the change is a single rename.
without_rule() {
  glob="$1"
  tmp="$(mktemp "$state/.debug.XXXXXX")"
  if [ -e "$file" ]; then
    awk -v g="$glob" '$1 != g' "$file" >"$tmp"
  fi
  printf '%s' "$tmp"
}

cmd="${1:-list}"

case "$cmd" in
  -h | --help | help)
    usage
    ;;
  list)
    if [ -s "$file" ]; then
      cat "$file"
    else
      echo "(no debug rules: the defaults apply)"
    fi
    ;;
  set)
    shift
    [ $# -ge 2 ] || die "set needs a glob and at least one word"
    glob="$1"
    shift
    for word in "$@"; do
      valid_word "$word" || die "unknown word '$word' (a level, dryrun, live, or skip=KIND)"
    done
    mkdir -p "$state"
    umask 077
    tmp="$(without_rule "$glob")"
    printf '%s %s\n' "$glob" "$*" >>"$tmp"
    mv "$tmp" "$file"
    echo "set: $glob $*"
    ;;
  unset)
    shift
    [ $# -eq 1 ] || die "unset needs exactly one glob"
    mkdir -p "$state"
    umask 077
    tmp="$(without_rule "$1")"
    mv "$tmp" "$file"
    echo "unset: $1"
    ;;
  clear)
    rm -f "$file"
    echo "cleared"
    ;;
  *)
    die "unknown command '$cmd'"
    ;;
esac
