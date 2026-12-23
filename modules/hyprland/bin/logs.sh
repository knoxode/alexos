# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr logs [options]

Read the operation log (~/.local/state/hypr/alexos.jsonl and its daily archives).

By default each line is a summary: the last two steps of the call path, and
`applied 0 of 1, 1 unchanged` or `plan 20 rule` in place of the data. Other
data is shown as coloured JSON. Use --verbose for everything, --raw for JSON lines.

  -f, --follow        keep following new records
  -p, --path GLOB     only records from an operation matching GLOB, e.g. 'workspaces.*'
                      (matches any operation in the record's call path)
  -l, --level LEVEL   this level and anything more severe: error warn info debug trace
  -s, --since DUR     only records newer than DUR: 90s, 30m, 2h, 3d
      --since-last    only records you have not seen: newer than the marker left by the
                      last run of this option. Looking moves the marker, so the next
                      run shows only what came after (see below). `aos hypr status`
                      counts unseen errors and warnings the same way.
  -n, --last N        only the last N matching records
  -v, --verbose       the full call path and every field of the data, not the summary
  -r, --raw           print the JSON lines instead of the readable form
      --color WHEN    auto (default: only on a terminal, never with NO_COLOR), always, never
      --width N       cut lines to N columns with a trailing ellipsis; default is the
                      terminal's width, 0 never cuts (ignored with --verbose and --raw)
      --files         list the log files and their sizes

The marker (~/.local/state/hypr/logs-seen) moves only when a --since-last run
showed everything that matters: no --path, no --last, and a level of warn or
less severe. A run that showed only part of the log leaves it where it was and
says so, so a warning is never marked seen without being shown. With no marker
yet, --since-last shows the last hour.

Examples:
  aos hypr logs -f -p 'events.monitor*'
  aos hypr logs --since-last -l warn
  aos hypr logs --since 1h --level warn
  aos hypr logs -n 20 -p workspaces.apply
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

follow=0
raw=0
verbose=0
width=
glob=""
level=""
since=""
since_last=0
last=""
list_files=0
color=auto

while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    -f | --follow) follow=1 ;;
    -r | --raw) raw=1 ;;
    -v | --verbose) verbose=1 ;;
    --width) width="${2:?--width needs a number}"; shift ;;
    --files) list_files=1 ;;
    --color) color="${2:?--color needs auto, always or never}"; shift ;;
    -p | --path) glob="${2:?--path needs a glob}"; shift ;;
    -l | --level) level="${2:?--level needs a level}"; shift ;;
    -s | --since) since="${2:?--since needs a duration}"; shift ;;
    --since-last) since_last=1 ;;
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

if [ -n "$width" ] && ! [[ "$width" =~ ^[0-9]+$ ]]; then
  echo "aos hypr logs: --width needs a number" >&2
  exit 2
fi
if [ -z "$width" ]; then
  width=0
  if [ -t 1 ]; then
    # The terminal's width: $COLUMNS if the shell exports it, else ask the
    # terminal. Either can fail (no controlling terminal), and this script runs
    # with errexit and pipefail, so a failure must be absorbed here: 0 means
    # "do not cut".
    cols="${COLUMNS:-}"
    if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
      cols="$(stty size </dev/tty 2>/dev/null || true)"
      cols="${cols##* }"
    fi
    if [[ "$cols" =~ ^[0-9]+$ ]]; then
      width="$cols"
    fi
  fi
fi
if [ "$verbose" = 1 ]; then
  width=0
fi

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

# --since-last: the cutoff is the marker, and a record must be newer than it.
# The marker is the timestamp of the newest record at the time of the last look
# (a record's own clock, so nothing depends on the time now), taken before the
# log is read: a record written meanwhile is newer than it and shows next time.
marker_file="$state/logs-seen"
strict=false
newest=""
no_marker=0
if [ "$since_last" = 1 ]; then
  if [ -n "$since" ]; then
    echo "aos hypr logs: --since-last and --since both set a start: use one" >&2
    exit 2
  fi
  if [ "$follow" = 1 ]; then
    echo "aos hypr logs: --since-last cannot be combined with --follow" >&2
    exit 2
  fi
  newest="$(tail -n 50 "$state/alexos.jsonl" 2>/dev/null | jq -R -r 'fromjson? | .ts // empty' 2>/dev/null | tail -n 1 || true)"
  mark="$(cat "$marker_file" 2>/dev/null || true)"
  if [[ "$mark" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}$ ]]; then
    cutoff="$mark"
    strict=true
  else
    no_marker=1
    cutoff="$(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S)"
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
  | select($cutoff == "" or (if $strict then (.ts // "") > $cutoff else (.ts // "") >= $cutoff end))
  | select($re == "" or (where | split(">") | any(.[]; test($re))))
'

# shellcheck disable=SC2016
pretty_defs='
  # A line is built as pieces: {c: colour code or "", t: text}. Cutting to the
  # width counts only the text, so colour codes never get split or counted.
  def vis: map(.t | length) | add // 0;
  def cut($n): reduce .[] as $p ({out: [], left: $n};
      if .left <= 0 then .
      elif ($p.t | length) <= .left then .out += [$p] | .left -= ($p.t | length)
      else .out += [{c: $p.c, t: $p.t[0:.left]}] | .left = 0 end) | .out;
  def fit($max): if $max <= 0 or vis <= $max then . else cut($max - 1) + [{c: "2", t: "…"}] end;
  def render: map(if $colour and .c != "" then "\u001b[\(.c)m\(.t)\u001b[0m" else .t end) | join("");

  def level_code: {"error": "1;31", "warn": "33", "info": "32", "debug": "36", "trace": "2"}[.] // "0";
  def pad5: (. + "     ")[0:5];
  def where: .path // .op // "-";

  # JSON as pieces: keys cyan, strings green, numbers yellow, true/false/null magenta.
  def joinp($s): . as $a | reduce range(0; length) as $i ([]; . + (if $i > 0 then [$s] else [] end) + $a[$i]);
  def j:
    if type == "object" then
      [{c: "2", t: "{"}]
      + (to_entries | map([{c: "36", t: (.key | tojson)}, {c: "2", t: ":"}] + (.value | j)) | joinp({c: "2", t: ","}))
      + [{c: "2", t: "}"}]
    elif type == "array" then
      [{c: "2", t: "["}] + (map(j) | joinp({c: "2", t: ","})) + [{c: "2", t: "]"}]
    elif type == "string" then [{c: "32", t: tojson}]
    elif type == "number" then [{c: "33", t: tojson}]
    else [{c: "35", t: tojson}] end;

  # Outer steps dim, the operation that logged in bold cyan. Only the last two
  # steps unless verbose; a leading dim "…>" says there were more.
  def path_pieces:
    (where | split(">")) as $all
    | (if $verbose or ($all | length) <= 2 then $all else $all[-2:] end) as $shown
    | (if ($shown | length) < ($all | length) then [{c: "2", t: "…>"}] else [] end)
      + ($shown[:-1] | map([{c: "2", t: .}, {c: "2", t: ">"}]) | add // [])
      + [{c: "1;36", t: $shown[-1]}];

  def msg: [{c: (if .level == "error" then "1;31" else "" end), t: .msg}];

  def plan_summary:
    (.data.actions | reduce .[] as $a ({}; .[$a.kind // "?"] += 1)) as $k
    | if ($k | length) == 0 then [{c: "2", t: "nothing planned"}]
      else [{c: "", t: ($k | to_entries | map("\(.value) \(.key)") | join(", "))}] end;

  def applied_summary:
    .data as $d
    | [{c: (if $d.applied > 0 then "1;32" else "2" end), t: "applied \($d.applied) of \($d.planned)"}]
      + (if ($d.unchanged // 0) > 0 then [{c: "2", t: ", \($d.unchanged) unchanged"}] else [] end)
      + (if ($d.skipped // 0) > 0 then [{c: "33", t: ", \($d.skipped) skipped"}] else [] end)
      + (if $d.dryrun == true then [{c: "33", t: " (dry run)"}] else [] end);

  # (Not `.x // null | type`: `false // null` is null, which would hide on_AC = false.)
  # The brightness record carries Unix times; show them as local clock times.
  def hhmm: strflocaltime("%H:%M");
  def brightness_summary:
    .data as $d
    | [{c: "", t: "\($d.percent)% on \(if $d.on_AC then "AC" else "battery" end)"}]
      + (if ($d.window_start | type) == "number" and ($d.window_end | type) == "number"
         then [{c: "2", t: ", window \($d.window_start | hhmm)–\($d.window_end | hhmm)"}] else [] end);

  # Pad the path to a common width so the messages line up in a column.
  def path_gap:
    if $verbose or $pathw <= 0 then []
    else (path_pieces | vis) as $v
      | [{c: "", t: ([range(0; ([$pathw - $v, 0] | max))] | map(" ") | join(""))}] end;

  def data_pieces: if .data == null then [] else [{c: "", t: "  "}] + (.data | j) end;

  def body:
    if $verbose then msg + data_pieces
    elif .msg == "plan" and ((.data.actions // null) | type) == "array"
      then msg + [{c: "", t: "  "}] + plan_summary
    elif .msg == "brightness" and (.data.percent | type) == "number" and (.data.on_AC | type) == "boolean"
      then msg + [{c: "", t: "  "}] + brightness_summary
    elif .msg == "applied" and ((.data.applied // null) | type) == "number" and ((.data.planned // null) | type) == "number"
      then applied_summary
    else msg + data_pieces end;

'

# shellcheck disable=SC2016
pretty_line='
  ([{c: "2", t: .ts[11:19]}, {c: "", t: " "}, {c: (.level | level_code), t: (.level | ascii_upcase | pad5)}, {c: "", t: " "}]
    + path_pieces + path_gap + [{c: "", t: "  "}] + body)
  | fit($width)
  | render
'
pretty_program="$pretty_defs$pretty_line"
# Pass one over the records: how wide the shortened path is, to line the messages up.
pathw_program="$pretty_defs"'
  path_pieces | vis
'

filter() {
  jq -R -c --unbuffered --argjson rank "$rank" --argjson strict "$strict" --arg cutoff "$cutoff" --arg re "$re" "$select_program"
}

verbose_json="$([ "$verbose" = 1 ] && echo true || echo false)"
pathw=0

render() {
  if [ "$raw" = 1 ]; then
    cat
  else
    jq -r --unbuffered --argjson colour "$colour" --argjson verbose "$verbose_json" --argjson width "$width" --argjson pathw "$pathw" "$pretty_program"
  fi
}

# The widest shortened path in these records, capped at half the line.
measure_paths() {
  local widest
  widest="$(jq -r --argjson colour false --argjson verbose "$verbose_json" --argjson width 0 --argjson pathw 0 "$pathw_program" | sort -n | tail -n 1)"
  widest="${widest:-0}"
  if [ "$width" -gt 0 ] && [ "$widest" -gt $((width / 2)) ]; then
    widest=$((width / 2))
  fi
  echo "$widest"
}

history() {
  if [ -n "$last" ]; then
    cat "${files[@]}" | filter | tail -n "$last"
  else
    cat "${files[@]}" | filter
  fi
}

if [ "$verbose" = 1 ] || [ "$raw" = 1 ]; then
  pathw=0
fi

# After a --since-last run: move the marker if everything that matters was
# shown, else say why it stayed. Called once the records are out.
finish_marker() {
  [ "$since_last" = 1 ] || return 0
  local partial=""
  if [ -n "$glob" ]; then partial="--path"; fi
  if [ -n "$last" ]; then partial="--last"; fi
  if [ "$rank" -lt 2 ]; then partial="--level error (warnings were not shown)"; fi
  if [ -n "$partial" ]; then
    echo "(marker not moved: $partial showed only part of the log)" >&2
  elif [ -n "$newest" ]; then
    printf '%s\n' "$newest" >"$marker_file.tmp" && mv -f "$marker_file.tmp" "$marker_file"
  fi
}

if [ "$follow" = 1 ]; then
  # Records arrive one at a time, so there is nothing to measure: a fixed gap.
  if [ "$verbose" != 1 ] && [ "$raw" != 1 ]; then
    pathw=40
    if [ "$width" -gt 0 ] && [ "$pathw" -gt $((width / 2)) ]; then
      pathw=$((width / 2))
    fi
  fi
  {
    # With --last, show that much history first; plain --follow starts at the end.
    if [ -n "$last" ]; then
      history
    fi
    tail -F -n 0 "$state/alexos.jsonl" 2>/dev/null | filter
  } | render
else
  records="$(history)"
  if [ -z "$records" ]; then
    if [ "$since_last" = 1 ]; then
      if [ "$no_marker" = 1 ]; then
        echo "nothing in the last hour (no marker yet)" >&2
      else
        echo "nothing new since ${cutoff#*T}" >&2
      fi
      finish_marker
    fi
    exit 0
  fi
  if [ "$since_last" = 1 ] && [ "$no_marker" = 1 ]; then
    echo "(no marker yet: showing the last hour)" >&2
  fi
  if [ "$verbose" != 1 ] && [ "$raw" != 1 ]; then
    pathw="$(printf '%s\n' "$records" | measure_paths)"
  fi
  printf '%s\n' "$records" | render
  finish_marker
fi
