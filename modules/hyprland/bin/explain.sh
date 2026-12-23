# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr explain OPERATION [-n COUNT]

Show the last plan an operation made, and what the pipeline did with it
(applied, skipped as unchanged, dry run). OPERATION is the operation's own
name, for example workspaces.apply or display.apply; a glob works too.

Plans are logged at debug level. If nothing is found, switch them on first:

  aos hypr debug set 'workspaces.*' debug

Options: -n COUNT, --color auto|always|never (default auto: only on a terminal).
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

op=""
count=1
color=auto

while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    -n | --last) count="${2:?-n needs a number}"; shift ;;
    --color) color="${2:?--color needs auto, always or never}"; shift ;;
    -*) echo "aos hypr explain: unknown option '$1'" >&2; exit 2 ;;
    *) op="$1" ;;
  esac
  shift
done

[ -n "$op" ] || { usage >&2; exit 2; }
[[ "$count" =~ ^[0-9]+$ ]] || { echo "aos hypr explain: -n needs a number" >&2; exit 2; }


colour=false
case "$color" in
  always) colour=true ;;
  never) colour=false ;;
  auto) if [ -z "${NO_COLOR:-}" ] && [ -t 1 ]; then colour=true; fi ;;
  *) echo "aos hypr explain: --color takes auto, always or never" >&2; exit 2 ;;
esac

files=()
for f in "$state"/alexos-*.jsonl "$state"/alexos.jsonl; do
  if [ -e "$f" ]; then
    files+=("$f")
  fi
done
[ ${#files[@]} -gt 0 ] || { echo "aos hypr explain: no logs in $state" >&2; exit 1; }

re="^$(printf '%s' "$op" | sed -e 's/[][\.^$+?(){}|]/\\&/g' -e 's/\*/.*/g')\$"

# shellcheck disable=SC2016  # jq program, not shell
program='
  def paint($code; $s): if $colour then "\u001b[\($code)m\($s)\u001b[0m" else $s end;
  def msg_code: {"plan": "36", "applied": "32", "skipped": "33", "dryrun": "35"}[.] // "0";
  def where: .path // .op // "";
  def last_segment: where | split(">") | last;
  def show:
    "  " + paint(.msg | msg_code; .msg)
    + (if .data == null then ""
       elif (.data | type == "object" and has("actions"))
         then ":\n" + ([.data.actions[] | "      " + paint("2"; tojson)] | join("\n"))
       else ": " + paint("2"; (.data | tojson)) end);

  split("\n")
  | map(fromjson? // empty)
  | map(select(type == "object" and (last_segment | test($re)))) as $records
  | ($records | [to_entries[] | select(.value.msg == "plan") | .key]) as $plans
  | if ($plans | length) == 0 then
      "NONE"
    else
      ($plans | to_entries | .[-$count:][]) as $p
      | $records[$p.value : ($plans[$p.key + 1] // ($records | length))] as $group
      | paint("1"; "── \($group[0].ts)  \($group[0] | where)"),
        ($group[] | show),
        ""
    end
'

out="$(cat "${files[@]}" | jq -Rrs --arg re "$re" --argjson count "$count" --argjson colour "$colour" "$program")"

if [ "$out" = "NONE" ]; then
  echo "no plan logged for '$op'." >&2
  echo "plans are logged at debug level; try: aos hypr debug set '${op%%.*}.*' debug" >&2
  exit 1
fi

printf '%s\n' "$out"
