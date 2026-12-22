usage() {
  cat <<'EOF'
aos hypr explain OPERATION [-n COUNT]

Show the last plan an operation made, and what the pipeline did with it
(applied, skipped as unchanged, dry run). OPERATION is the operation's own
name, for example workspaces.apply or display.apply; a glob works too.

Plans are logged at debug level. If nothing is found, switch them on first:

  aos hypr debug set 'workspaces.*' debug
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

op=""
count=1

while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    -n | --last) count="${2:?-n needs a number}"; shift ;;
    -*) echo "aos hypr explain: unknown option '$1'" >&2; exit 2 ;;
    *) op="$1" ;;
  esac
  shift
done

[ -n "$op" ] || { usage >&2; exit 2; }
[[ "$count" =~ ^[0-9]+$ ]] || { echo "aos hypr explain: -n needs a number" >&2; exit 2; }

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
  def where: .path // .op // "";
  def last_segment: where | split(">") | last;
  def show:
    "  " + .msg
    + (if .data == null then ""
       elif (.data | type == "object" and has("actions"))
         then ":\n" + ([.data.actions[] | "      " + tojson] | join("\n"))
       else ": " + (.data | tojson) end);

  split("\n")
  | map(fromjson? // empty)
  | map(select(type == "object" and (last_segment | test($re)))) as $records
  | ($records | [to_entries[] | select(.value.msg == "plan") | .key]) as $plans
  | if ($plans | length) == 0 then
      "NONE"
    else
      ($plans | to_entries | .[-$count:][]) as $p
      | $records[$p.value : ($plans[$p.key + 1] // ($records | length))] as $group
      | "── \($group[0].ts)  \($group[0] | where)",
        ($group[] | show),
        ""
    end
'

out="$(cat "${files[@]}" | jq -Rrs --arg re "$re" --argjson count "$count" "$program")"

if [ "$out" = "NONE" ]; then
  echo "no plan logged for '$op'." >&2
  echo "plans are logged at debug level; try: aos hypr debug set '${op%%.*}.*' debug" >&2
  exit 1
fi

printf '%s\n' "$out"
