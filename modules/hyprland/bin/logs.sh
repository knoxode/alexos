usage() {
  cat <<'EOF'
aos hypr logs [options]

Read the operation log (~/.local/state/hypr/alexos.jsonl and its daily archives).

  -f, --follow        keep following new records
  -p, --path GLOB     only records from an operation matching GLOB, e.g. 'workspaces.*'
                      (matches any operation in the record's call path)
  -l, --level LEVEL   this level and anything more severe: error warn info debug trace
  -s, --since DUR     only records newer than DUR: 90s, 30m, 2h, 3d
  -n, --last N        only the last N matching records
  -r, --raw           print the JSON lines instead of the readable form
      --color WHEN    auto (default: only on a terminal, never with NO_COLOR), always, never
      --files         list the log files and their sizes

Examples:
  aos hypr logs -f -p 'events.monitor*'
  aos hypr logs --since 1h --level warn
  aos hypr logs -n 20 -p workspaces.apply
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

follow=0
raw=0
glob=""
level=""
since=""
last=""
list_files=0
color=auto

while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    -f | --follow) follow=1 ;;
    -r | --raw) raw=1 ;;
    --files) list_files=1 ;;
    --color) color="${2:?--color needs auto, always or never}"; shift ;;
    -p | --path) glob="${2:?--path needs a glob}"; shift ;;
    -l | --level) level="${2:?--level needs a level}"; shift ;;
    -s | --since) since="${2:?--since needs a duration}"; shift ;;
    -n | --last) last="${2:?--last needs a number}"; shift ;;
    *) echo "aos hypr logs: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

# Archives are named alexos-<day>.jsonl and sort before alexos.jsonl, so a
# plain listing is oldest first.
files=()
for f in "$state"/alexos-*.jsonl "$state"/alexos.jsonl; do
  if [ -e "$f" ]; then
    files+=("$f")
  fi
done

if [ "$list_files" = 1 ]; then
  if [ ${#files[@]} -eq 0 ]; then
    echo "no logs in $state"
  else
    du -h "${files[@]}"
  fi
  exit 0
fi

if [ ${#files[@]} -eq 0 ]; then
  echo "aos hypr logs: no logs in $state" >&2
  exit 1
fi


colour=false
case "$color" in
  always) colour=true ;;
  never) colour=false ;;
  auto) if [ -z "${NO_COLOR:-}" ] && [ -t 1 ]; then colour=true; fi ;;
  *) echo "aos hypr logs: --color takes auto, always or never" >&2; exit 2 ;;
esac

rank=5
case "$level" in
  "") rank=5 ;;
  error) rank=1 ;;
  warn) rank=2 ;;
  info) rank=3 ;;
  debug) rank=4 ;;
  trace) rank=5 ;;
  *) echo "aos hypr logs: unknown level '$level' (error warn info debug trace)" >&2; exit 2 ;;
esac

cutoff=""
if [ -n "$since" ]; then
  if [[ "$since" =~ ^([0-9]+)([smhd])$ ]]; then
    n="${BASH_REMATCH[1]}"
    case "${BASH_REMATCH[2]}" in
      s) secs=$n ;;
      m) secs=$((n * 60)) ;;
      h) secs=$((n * 3600)) ;;
      d) secs=$((n * 86400)) ;;
    esac
    # Record timestamps are local time, ISO formatted, so they compare as text.
    cutoff="$(date -d "-${secs} seconds" +%Y-%m-%dT%H:%M:%S)"
  else
    echo "aos hypr logs: bad duration '$since' (try 90s, 30m, 2h, 3d)" >&2
    exit 2
  fi
fi

if [ -n "$last" ] && ! [[ "$last" =~ ^[0-9]+$ ]]; then
  echo "aos hypr logs: --last needs a number" >&2
  exit 2
fi

# A glob becomes an anchored regex: dots are literal, * is anything.
re=""
if [ -n "$glob" ]; then
  re="^$(printf '%s' "$glob" | sed -e 's/[][\.^$+?(){}|]/\\&/g' -e 's/\*/.*/g')\$"
fi

# shellcheck disable=SC2016  # jq program, not shell
select_program='
  def rank: {"error": 1, "warn": 2, "info": 3, "debug": 4, "trace": 5}[.] // 5;
  def where: .path // .op // "";
  fromjson?
  | select(type == "object")
  | select((.level | rank) <= $rank)
  | select($cutoff == "" or (.ts // "") >= $cutoff)
  | select($re == "" or (where | split(">") | any(.[]; test($re))))
'

# shellcheck disable=SC2016
pretty_program='
  def paint($code; $s): if $colour then "\u001b[\($code)m\($s)\u001b[0m" else $s end;
  def level_code: {"error": "1;31", "warn": "33", "info": "32", "debug": "36", "trace": "2"}[.] // "0";
  def pad5: (. + "     ")[0:5];
  def where: .path // .op // "-";
  # Outer operations dim, the operation that logged in bold cyan.
  def painted_path:
    where | split(">") as $segs
    | ($segs[:-1] | map(paint("2"; .) + paint("2"; ">")) | join("")) + paint("1;36"; $segs[-1]);
  def data: if .data == null then ""
            else (.data | tojson) as $d
                 | "  " + paint("2"; (if ($d | length) > 240 then $d[0:240] + "…" else $d end))
            end;
  paint("2"; .ts[11:19])
  + " " + paint(.level | level_code; .level | ascii_upcase | pad5)
  + " " + painted_path
  + "  " + (if .level == "error" then paint("1;31"; .msg) else .msg end)
  + data
'

filter() {
  jq -R -c --unbuffered --argjson rank "$rank" --arg cutoff "$cutoff" --arg re "$re" "$select_program"
}

render() {
  if [ "$raw" = 1 ]; then
    cat
  else
    jq -r --unbuffered --argjson colour "$colour" "$pretty_program"
  fi
}

history() {
  if [ -n "$last" ]; then
    cat "${files[@]}" | filter | tail -n "$last"
  else
    cat "${files[@]}" | filter
  fi
}

if [ "$follow" = 1 ]; then
  {
    # With --last, show that much history first; plain --follow starts at the end.
    if [ -n "$last" ]; then
      history
    fi
    tail -F -n 0 "$state/alexos.jsonl" 2>/dev/null | filter
  } | render
else
  history | render
fi
