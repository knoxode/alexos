#!/usr/bin/env bash
# Tests for `aos hypr` (logs, debug, explain, dev gating), against a fixture
# log in a temporary state directory. Never touches the real state directory.
#
#   bash modules/hyprland/tests/tools_test.sh
#
# Builds `aos` from the nomad configuration (so the module's registration is
# part of what is tested), or uses AOS=<store path of the aos package>.
# Needs a Lua 5.4 for the debug-file round trip: `lua` on PATH, or nix.
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../../.." || exit 1

passed=0
failed=0

if [ -z "${AOS:-}" ]; then
  AOS="$(nix build --no-link --print-out-paths '.#nixosConfigurations.nomad.config.alexos.aos.package' 2>/dev/null | tail -1)"
fi
[ -d "$AOS/bin" ] || { echo "could not build aos"; exit 1; }
export PATH="$AOS/bin:$PATH"

if command -v lua >/dev/null 2>&1; then
  LUA=(lua)
else
  LUA=(nix shell nixpkgs#lua5_4 --command lua)
fi

state="$(mktemp -d)"
trap 'rm -rf "$state"' EXIT
export XDG_STATE_HOME="$state"
mkdir -p "$state/hypr"

ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL %s\n     %s\n' "$1" "$2"; }

# expect NAME EXPECTED ACTUAL
expect() {
  if [ "$2" = "$3" ]; then ok; else bad "$1" "expected [$2], got [$3]"; fi
}
# expect_has NAME NEEDLE HAYSTACK
expect_has() {
  if [[ "$3" == *"$2"* ]]; then ok; else bad "$1" "missing [$2] in [$3]"; fi
}
expect_lacks() {
  if [[ "$3" != *"$2"* ]]; then ok; else bad "$1" "unexpected [$2] in [$3]"; fi
}

cat >"$state/hypr/alexos-2026-12-20.jsonl" <<'EOF'
{"ts":"2026-12-20T09:00:00","level":"info","path":"events.startup","msg":"started"}
{"ts":"2026-12-20T09:00:01","level":"debug","path":"events.startup>workspaces.layout>workspaces.apply","msg":"plan","data":{"actions":[{"kind":"rule","workspace":"1"}]}}
EOF
cat >"$state/hypr/alexos.jsonl" <<'EOF'
{"ts":"2026-12-21T10:00:00","level":"error","path":"events.monitorChange>display.configure","msg":"boom"}
not json at all
{"ts":"2026-12-21T10:00:05","level":"debug","path":"events.monitorChange>workspaces.layout>workspaces.apply","msg":"plan","data":{"actions":[{"kind":"rule","workspace":"6"},{"kind":"bind","key":"1"}]}}
{"ts":"2026-12-21T10:00:05","level":"debug","path":"events.monitorChange>workspaces.layout>workspaces.apply","msg":"applied","data":{"applied":2}}
{"ts":"2026-12-21T10:00:06","level":"warn","op":"legacy.op","msg":"old field name"}
EOF

# ---- aos itself ------------------------------------------------------------

out="$(aos)"
expect_has "aos lists the hypr module" "hypr" "$out"
out="$(aos nope 2>&1)"; rc=$?
expect "aos rejects an unknown module" "2" "$rc"
expect_has "aos says why" "unknown module 'nope'" "$out"
expect_has "aos hypr lists its commands" "explain" "$(aos hypr)"

# ---- logs ------------------------------------------------------------------

all="$(aos hypr logs)"
expect "logs reads the archive and the live file in order" "6" "$(printf '%s\n' "$all" | wc -l)"
expect "logs puts the archive first" "09:00:00" "$(printf '%s\n' "$all" | head -1 | cut -c1-8)"
expect_has "logs reads the legacy op field" "legacy.op" "$all"
expect_lacks "logs skips a corrupt line" "not json" "$all"

expect "logs --level warn keeps warn and error only" "2" "$(aos hypr logs -l warn | wc -l)"
expect "logs --path matches any segment of the call path" "3" "$(aos hypr logs -p 'workspaces.*' | wc -l)"
expect "logs --path with no wildcard is exact" "2" "$(aos hypr logs -p events.startup | wc -l)"
expect "logs --path does not match inside a name" "0" "$(aos hypr logs -p 'workspaces' | wc -l)"
expect "logs --last takes the tail" "2" "$(aos hypr logs -n 2 | wc -l)"
expect_has "logs --raw prints JSON" '{"ts":' "$(aos hypr logs -n 1 -r)"
expect_has "logs --files lists the archive" "alexos-2026-12-20.jsonl" "$(aos hypr logs --files)"

out="$(aos hypr logs --since 1h 2>&1)"; rc=$?
expect "logs --since finds nothing in old records (still success)" "0" "$rc"
expect "logs --since prints nothing for old records" "" "$out"
out="$(aos hypr logs --since soon 2>&1)"; rc=$?
expect "logs rejects a bad duration" "2" "$rc"
aos hypr logs -l loud >/dev/null 2>&1; expect "logs rejects a bad level" "2" "$?"

# a record from this moment is found by --since
now="$(date +%Y-%m-%dT%H:%M:%S)"
printf '{"ts":"%s","level":"info","path":"fresh.op","msg":"just now"}\n' "$now" >>"$state/hypr/alexos.jsonl"
expect_has "logs --since includes a fresh record" "just now" "$(aos hypr logs --since 5m)"

# follow: sees a matching record written afterwards, ignores the others
followed="$state/followed.txt"
(timeout 4 aos hypr logs -f -p 'live.*' >"$followed" 2>&1 &)
sleep 1.5
printf '{"ts":"%s","level":"info","path":"live.test","msg":"hello follow"}\n' "$now" >>"$state/hypr/alexos.jsonl"
printf '{"ts":"%s","level":"info","path":"other.op","msg":"not for me"}\n' "$now" >>"$state/hypr/alexos.jsonl"
sleep 3
expect_has "logs -f shows a new matching record" "hello follow" "$(cat "$followed")"
expect_lacks "logs -f filters the rest" "not for me" "$(cat "$followed")"

# ---- explain ---------------------------------------------------------------

out="$(aos hypr explain workspaces.apply)"
expect_has "explain shows the last plan's actions" '"workspace":"6"' "$out"
expect_has "explain shows what happened to it" "applied" "$out"
expect_lacks "explain shows only the last plan" '"workspace":"1"' "$out"
expect "explain -n 2 shows two plans" "2" "$(aos hypr explain workspaces.apply -n 2 | grep -c '──')"
out="$(aos hypr explain nothing.here 2>&1)"; rc=$?
expect "explain with no plan fails" "1" "$rc"
expect_has "explain says how to get one" "aos hypr debug set" "$out"

# ---- debug: the file it writes must be read correctly by the config --------

aos hypr debug set 'workspaces.*' trace >/dev/null
aos hypr debug set workspaces.apply debug dryrun skip=bind,focus >/dev/null
aos hypr debug set 'brightness.*' off >/dev/null
aos hypr debug set 'workspaces.*' debug >/dev/null   # replaces, does not duplicate
expect "debug set replaces a rule for the same glob" "1" "$(grep -c '^workspaces\.\* ' "$state/hypr/debug")"
expect "debug keeps the file private" "600" "$(stat -c %a "$state/hypr/debug")"
aos hypr debug unset 'brightness.*' >/dev/null
expect_lacks "debug unset removes a rule" "brightness" "$(aos hypr debug list)"
aos hypr debug set x frobnicate >/dev/null 2>&1; expect "debug rejects an unknown word" "2" "$?"
aos hypr debug set onlyglob >/dev/null 2>&1; expect "debug set needs a word" "2" "$?"

cat >"$state/roundtrip.lua" <<EOF
package.path = "modules/hyprland/lua/?.lua;" .. package.path
local rules = require("core.rules")
local file = io.open("$state/hypr/debug")
local text = file:read("a")
file:close()

local parsed, problems = rules.parse(text)
print("problems=" .. #problems)
print("level_workspaces=" .. tostring(rules.level_for(parsed, "workspaces.layout")))
print("level_apply=" .. tostring(rules.level_for(parsed, "workspaces.apply")))
local dryrun, skip = rules.modifiers_for(parsed, "workspaces.apply")
print("dryrun=" .. tostring(dryrun))
print("skip_bind=" .. tostring(skip and skip.bind))
print("skip_focus=" .. tostring(skip and skip.focus))
local other_dryrun = rules.modifiers_for(parsed, "display.apply")
print("other_dryrun=" .. tostring(other_dryrun))
EOF
round="$("${LUA[@]}" "$state/roundtrip.lua" 2>&1)"
expect_has "the config's parser accepts what debug wrote" "problems=0" "$round"
expect_has "level for workspaces.* is debug (4)" "level_workspaces=4" "$round"
expect_has "dryrun round-trips" "dryrun=true" "$round"
expect_has "skip round-trips" "skip_bind=true" "$round"
expect_has "skip round-trips (second kind)" "skip_focus=true" "$round"
expect_has "a dryrun rule does not leak to other operations" "other_dryrun=nil" "$round"

aos hypr debug clear >/dev/null
expect_has "debug clear empties it" "no debug rules" "$(aos hypr debug)"


# ---- aos hypr sun ------------------------------------------------------------------
sun_w="$state/sunworld"; sun_stub="$sun_w/stub"
sun_reset() { rm -rf "$sun_w"; mkdir -p "$sun_w/st/hypr" "$sun_w/cfg/hypr" "$sun_stub"; : >"$sun_w/curl.log"; }
cat >"$state/curl-stub" <<'EOF'
#!/usr/bin/env bash
# A fake curl: CURL_MODE=ok | v6fail (only -4 works) | down | junk
echo "$*" >>"$CURL_LOG"
v4=0; for a in "$@"; do [ "$a" = "-4" ] && v4=1; done
case "$CURL_MODE" in
  ok) ;;
  v6fail) [ "$v4" = 1 ] || { echo "curl: (28) Connection timed out" >&2; exit 28; } ;;
  down) echo "curl: (7) no route" >&2; exit 7 ;;
  junk) echo "<html>oops</html>"; exit 0 ;;
esac
echo '{"results":{"sunrise":"2026-12-22T07:51:00+00:00","sunset":"2026-12-22T15:53:00+00:00"},"status":"OK"}'
EOF
chmod +x "$state/curl-stub"
sun() { # run aos hypr sun with the fake curl in front
  XDG_STATE_HOME="$sun_w/st" XDG_CONFIG_HOME="$sun_w/cfg" CURL_LOG="$sun_w/curl.log" AOS_HYPR_CURL="$state/curl-stub" TZ=UTC aos hypr sun "$@" 2>&1
}

sun_reset
expect_has "sun show: nothing yet says the default window" "default, 06:00 to 22:00" "$(sun)"
expect_has "sun show: and that nothing was tried" "no lookup has been tried yet" "$(sun show)"

CURL_MODE=ok sun fetch 51.75 -1.25 >/dev/null; rc=$?
expect "sun fetch: success exits 0" "0" "$rc"
expect "sun fetch: saves today's date" "$(date +%F)" "$(jq -r .date "$sun_w/st/hypr/sun.json")"
expect "sun fetch: and the sunrise as epoch seconds" "$(date -u -d 2026-12-22T07:51:00 +%s)" "$(jq -r .sunrise "$sun_w/st/hypr/sun.json")"
expect "sun fetch: and the sunset" "$(date -u -d 2026-12-22T15:53:00 +%s)" "$(jq -r .sunset "$sun_w/st/hypr/sun.json")"
expect_has "sun fetch: asks for the coordinates it was given" "lat=51.75&lng=-1.25" "$(cat "$sun_w/curl.log")"
expect_lacks "sun fetch: no stray temporary file is left" "tmp" "$(ls "$sun_w/st/hypr")"
out="$(sun show)"
expect_has "sun show: today's times" "sunrise 07:51, sunset 15:53 today" "$out"
expect_has "sun show: the lookup worked" "worked" "$out"

# a minute guard stops a second start straight after the first
sun_reset; CURL_MODE=ok sun fetch 51.75 -1.25 >/dev/null; : >"$sun_w/curl.log"
CURL_MODE=ok sun fetch 51.75 -1.25 >/dev/null; rc=$?
expect "sun fetch: a second start within a minute does nothing" "0" "$rc"
expect "sun fetch: and does not call curl" "0" "$(wc -l <"$sun_w/curl.log" | tr -d ' ')"
CURL_MODE=ok sun fetch 51.75 -1.25 --force >/dev/null
expect "sun fetch --force goes ahead" "1" "$(grep -c . "$sun_w/curl.log" | tr -d ' ')"

# IPv6 hangs, IPv4 works: the second try with -4 rescues it
sun_reset; CURL_MODE=v6fail sun fetch 51.75 -1.25 >/dev/null; rc=$?
expect "sun fetch: IPv6 failing falls back to IPv4" "0" "$rc"
expect_has "sun fetch: the retry used -4" "-4 " "$(cat "$sun_w/curl.log")"
expect "sun fetch: and saved the times" "$(date +%F)" "$(jq -r .date "$sun_w/st/hypr/sun.json")"

# nothing works: no data, the attempt and the reason are saved, exit 1
sun_reset; CURL_MODE=down sun fetch 51.75 -1.25 >/dev/null; rc=$?
expect "sun fetch: no network exits 1" "1" "$rc"
expect "sun fetch: no times saved" "null" "$(jq -r '.sunrise // "null"' "$sun_w/st/hypr/sun.json")"
expect_has "sun fetch: the reason is saved" "no answer" "$(jq -r .error "$sun_w/st/hypr/sun.json")"
expect_has "sun show: says the lookup failed" "failed: no answer" "$(sun show)"
sun_reset; CURL_MODE=junk sun fetch 51.75 -1.25 >/dev/null; rc=$?
expect "sun fetch: an answer that is not JSON exits 1" "1" "$rc"
expect_has "sun fetch: and says it was not understood" "not understood" "$(jq -r .error "$sun_w/st/hypr/sun.json")"
out="$(CURL_MODE=down sun fetch 51.75 -1.25 --force)"
expect_has "sun fetch --force says what went wrong" "no answer from" "$out"

# an earlier good result is kept when a later attempt fails
sun_reset; CURL_MODE=ok sun fetch 51.75 -1.25 >/dev/null; CURL_MODE=down sun fetch 51.75 -1.25 --force >/dev/null 2>&1
expect "sun fetch: a failed attempt keeps today's times" "$(date +%F)" "$(jq -r .date "$sun_w/st/hypr/sun.json")"

# coordinates from host.lua, and bad input
sun_reset; printf 'return {\n  latitude = 12.5,\n  longitude = -3.25,\n}\n' >"$sun_w/cfg/hypr/host.lua"
CURL_MODE=ok sun fetch >/dev/null
expect_has "sun fetch: without arguments the coordinates come from host.lua" "lat=12.5&lng=-3.25" "$(cat "$sun_w/curl.log")"
sun_reset; out="$(sun fetch)"; rc=$?
expect "sun fetch: no coordinates anywhere exits 2" "2" "$rc"
sun fetch banana 1 >/dev/null; expect "sun fetch: a bad coordinate exits 2" "2" "$?"
sun nope >/dev/null; expect "sun: an unknown command exits 2" "2" "$?"
printf 'not json' >"$sun_w/st/hypr/sun.json"
expect_has "sun show: a damaged file is treated as empty" "nothing for today" "$(sun show)"
CURL_MODE=ok sun fetch 51.75 -1.25 >/dev/null
expect "sun fetch: and is replaced by a good one" "$(date +%F)" "$(jq -r .date "$sun_w/st/hypr/sun.json")"

# ---- logs --since-last ------------------------------------------------------------
sl="$state/sincelast"; mkdir -p "$sl/hypr"
lg() { XDG_STATE_HOME="$sl" aos hypr logs --color never "$@"; }
rec() { printf '{"ts":"%s","level":"%s","path":"%s","msg":"%s"}\n' "$1" "$2" "$3" "$4" >>"$sl/hypr/alexos.jsonl"; }
sl_reset() { rm -rf "$sl/hypr"; mkdir -p "$sl/hypr"; }

sl_reset
rec 2020-01-01T10:00:00 warn a old-one
out="$(lg --since-last 2>&1)"; rc=$?
expect "since-last: nothing in the last hour is still success" "0" "$rc"
expect_has "since-last: no marker yet says so" "no marker yet" "$out"
expect_lacks "since-last: old records are not shown" "old-one" "$out"
expect "since-last: looking leaves a marker at the newest record" "2020-01-01T10:00:00" "$(cat "$sl/hypr/logs-seen")"

sl_reset
rec 2026-12-22T10:00:00 info a before-marker
rec 2026-12-22T10:00:05 warn a at-marker
rec 2026-12-22T10:00:09 error b after-marker
echo 2026-12-22T10:00:05 >"$sl/hypr/logs-seen"
out="$(lg --since-last 2>/dev/null)"
expect_has "since-last: a record newer than the marker is shown" "after-marker" "$out"
expect_lacks "since-last: one at the marker is not (strictly newer)" "at-marker" "$out"
expect_lacks "since-last: nor an older one" "before-marker" "$out"
expect "since-last: the marker moves to the newest record" "2026-12-22T10:00:09" "$(cat "$sl/hypr/logs-seen")"
out="$(lg --since-last 2>&1)"
expect_has "since-last: a second look shows nothing new" "nothing new since 10:00:09" "$out"
expect_lacks "since-last: and no records" "after-marker" "$out"
rec 2026-12-22T10:05:00 warn c later-one
expect_has "since-last: a record written after the look shows next time" "later-one" "$(lg --since-last 2>/dev/null)"

# only a run that showed everything that matters moves the marker
sl_reset
rec 2026-12-22T10:00:00 warn a one
rec 2026-12-22T10:00:01 error b two
rec 2026-12-22T10:00:02 info c three
echo 2026-12-21T00:00:00 >"$sl/hypr/logs-seen"
out="$(lg --since-last -p 'a' 2>&1)"
expect_has "since-last: --path says the marker stayed" "marker not moved: --path" "$out"
expect "since-last: and it stayed" "2026-12-21T00:00:00" "$(cat "$sl/hypr/logs-seen")"
out="$(lg --since-last -n 1 2>&1)"
expect_has "since-last: --last says the marker stayed" "marker not moved: --last" "$out"
expect "since-last: --last left it" "2026-12-21T00:00:00" "$(cat "$sl/hypr/logs-seen")"
out="$(lg --since-last -l error 2>&1)"
expect_has "since-last: --level error says the warnings were not shown" "warnings were not shown" "$out"
expect "since-last: --level error left it" "2026-12-21T00:00:00" "$(cat "$sl/hypr/logs-seen")"
out="$(lg --since-last -l warn 2>&1)"
expect_lacks "since-last: --level warn shows the warnings" "three" "$out"
expect "since-last: --level warn moves it (everything that matters was shown)" "2026-12-22T10:00:02" "$(cat "$sl/hypr/logs-seen")"

# misuse and a broken marker
lg --since-last --since 1h >/dev/null 2>&1; expect "since-last with --since is refused" "2" "$?"
lg --since-last -f >/dev/null 2>&1; expect "since-last with --follow is refused" "2" "$?"
out="$(lg --since-last --since 1h 2>&1)"
expect_has "since-last: the refusal says why" "use one" "$out"
echo "not a time" >"$sl/hypr/logs-seen"
expect_has "since-last: a broken marker counts as none" "no marker yet" "$(lg --since-last 2>&1)"
sl_reset; : >"$sl/hypr/alexos.jsonl"
lg --since-last >/dev/null 2>&1; expect "since-last: an empty log is fine" "0" "$?"
expect "since-last: and leaves no marker" "no" "$([ -e "$sl/hypr/logs-seen" ] && echo yes || echo no)"

# ---- logs: summary, path, JSON colour, width --------------------------------
esc=$'\033'

fmt="$(mktemp -d)"; mkdir -p "$fmt/hypr"
cat >"$fmt/hypr/alexos.jsonl" <<'EOF'
{"ts":"2026-12-22T03:00:00","level":"debug","path":"ipc.power.source>events.powerChange>events.powerSourceChanged>display.configure>display.apply","msg":"applied","data":{"applied":0,"dryrun":false,"planned":1,"skipped":0,"unchanged":1}}
{"ts":"2026-12-22T03:00:01","level":"debug","path":"a>b>c","msg":"applied","data":{"applied":2,"dryrun":false,"planned":3,"skipped":1,"unchanged":0}}
{"ts":"2026-12-22T03:00:02","level":"debug","path":"x>display.apply","msg":"applied","data":{"applied":0,"dryrun":true,"planned":2,"skipped":0,"unchanged":0}}
{"ts":"2026-12-22T03:00:03","level":"debug","path":"events.a>workspaces.apply","msg":"plan","data":{"actions":[{"kind":"rule"},{"kind":"rule"},{"kind":"bind"}],"system":"workspaces"}}
{"ts":"2026-12-22T03:00:04","level":"debug","path":"events.a>display.apply","msg":"plan","data":{"actions":[],"system":"display"}}
{"ts":"2026-12-22T03:00:05","level":"info","path":"ipc.power.source","msg":"called","data":{"args":["ac"],"ok":true,"none":null,"n":1.5}}
{"ts":"2026-12-22T03:00:06","level":"debug","path":"z","msg":"applied","data":{"applied":2}}
EOF
fl() { XDG_STATE_HOME="$fmt" aos hypr logs "$@"; }
sumout="$(fl --color never)"
verb="$(fl --color never --verbose)"

expect_has "summary: applied counts and unchanged" "applied 0 of 1, 1 unchanged" "$sumout"
expect_has "summary: applied with skipped" "applied 2 of 3, 1 skipped" "$sumout"
expect_has "summary: dry run is flagged" "applied 0 of 2 (dry run)" "$sumout"
expect_has "summary: plan counts by kind" "plan  2 rule, 1 bind" "$sumout"
expect_has "summary: an empty plan says so" "plan  nothing planned" "$sumout"
expect_lacks "summary: the system field is not shown" '"system"' "$sumout"
expect_has "an applied record without a plan count falls back to its JSON" '{"applied":2}' "$sumout"
expect_has "other data stays as JSON" '{"args":["ac"],"ok":true,"none":null,"n":1.5}' "$sumout"

expect_has "path: only the last two steps, with a leading ellipsis" "…>display.configure>display.apply" "$sumout"
expect_lacks "path: the root is not shown by default" "ipc.power.source>events" "$sumout"
expect_has "path: three steps keep the last two" "DEBUG …>b>c" "$sumout"
expect_lacks "path: the dropped step is gone" "a>b>c" "$sumout"
expect_has "path: two steps are shown whole, no ellipsis" "x>display.apply" "$sumout"
expect_lacks "path: no ellipsis when nothing was cut" "…>x" "$sumout"
expect_has "verbose: the full path" "ipc.power.source>events.powerChange>events.powerSourceChanged>display.configure>display.apply" "$verb"
expect_has "verbose: the full data" '{"applied":0,"dryrun":false,"planned":1,"skipped":0,"unchanged":1}' "$verb"
expect_has "verbose: the whole plan" '"actions":[{"kind":"rule"},{"kind":"rule"},{"kind":"bind"}]' "$verb"
expect_has "-v is --verbose" "unchanged\":1}" "$(fl --color never -v)"

col="$(fl --color always)"
expect_has "json: keys are cyan" "${esc}[36m\"args\"" "$col"
expect_has "json: strings are green" "${esc}[32m\"ac\"" "$col"
expect_has "json: numbers are yellow" "${esc}[33m1.5" "$col"
expect_has "json: true and null are magenta" "${esc}[35mnull" "$col"
expect_has "summary: a non-zero applied is bold green" "${esc}[1;32mapplied 2 of 3" "$col"
expect_has "summary: a zero applied is dim" "${esc}[2mapplied 0 of 1" "$col"
expect "summary: colour only adds codes" "$sumout" "$(printf '%s\n' "$col" | sed 's/\x1b\[[0-9;]*m//g')"
expect "verbose: colour only adds codes" "$verb" "$(fl --color always -v | sed 's/\x1b\[[0-9;]*m//g')"

cutw="$(fl --color never --width 60)"
over="$(printf '%s\n' "$cutw" | awk '{ if (length($0) > 60) n++ } END { print n + 0 }')"
expect "width: no line is longer than the width" "0" "$over"
expect_has "width: a cut line ends in an ellipsis" "…" "$cutw"
expect "width: nothing is cut when everything fits" "$(fl --color never --width 0)" "$(fl --color never --width 400)"
cutc="$(fl --color always --width 60)"
expect "width: counts text, not colour codes" "0" "$(printf '%s\n' "$cutc" | sed 's/\x1b\[[0-9;]*m//g' | awk '{ if (length($0) > 60) n++ } END { print n + 0 }')"
unbalanced="$(printf '%s\n' "$cutc" | awk '{ o = gsub(/\033\[[1-9][0-9;]*m/, "&"); c = gsub(/\033\[0m/, "&"); if (o != c) n++ } END { print n + 0 }')"
expect "width: a cut never leaves a colour open" "0" "$unbalanced"
expect "width 0 never cuts" "$sumout" "$(fl --color never --width 0)"
expect "verbose ignores the width" "$verb" "$(fl --color never -v --width 40)"
fl --width wide >/dev/null 2>&1; expect "logs rejects a bad --width" "2" "$?"
expect_has "raw is still the JSON line" '"applied":0,"dryrun":false' "$(fl -r)"
rm -rf "$fmt"

# ---- logs: aligned messages, brightness summary -------------------------------

al="$(mktemp -d)"; mkdir -p "$al/hypr"
cat >"$al/hypr/alexos.jsonl" <<'EOF'
{"ts":"2026-12-22T04:00:00","level":"info","path":"a>b","msg":"first"}
{"ts":"2026-12-22T04:00:01","level":"info","path":"ccccccc>dddddddddddd>eeeeeeeeeeeeeeee","msg":"second"}
{"ts":"2026-12-22T04:00:02","level":"info","path":"ipc.x","msg":"third"}
{"ts":"2026-12-22T04:00:03","level":"debug","path":"x>brightness.update","msg":"brightness","data":{"on_AC":true,"percent":1,"window_end":1797976800,"window_start":1797919200}}
{"ts":"2026-12-22T04:00:04","level":"debug","path":"x>brightness.update","msg":"brightness","data":{"on_AC":false,"percent":25}}
{"ts":"2026-12-22T04:00:05","level":"debug","path":"x>brightness.update","msg":"brightness","data":{"percent":"high"}}
EOF
al_logs() { XDG_STATE_HOME="$al" TZ=UTC aos hypr logs --color never "$@"; }
col_of() { awk -v w="$1" '{ print index($0, w) }'; }
first="$(al_logs | sed -n 1p | col_of first)"
second="$(al_logs | sed -n 2p | col_of second)"
third="$(al_logs | sed -n 3p | col_of third)"
expect "messages line up in one column" "$second:$second" "$first:$third"
expect_has "the column is past the longest path" "…>dddddddddddd>eeeeeeeeeeeeeeee  second" "$(al_logs)"
expect_has "verbose is not padded" "INFO  a>b  first" "$(al_logs -v)"
expect "raw is not padded" "0" "$(al_logs -r | grep -c '   ')"
expect "padding is capped at half the width, so a short message survives a narrow terminal" "1" "$(al_logs --width 50 | grep -c 'first')"

lo="$(al_logs)"
expect_has "brightness: percent, source and window in local time" "1% on AC, window $(TZ=UTC date -d @1797919200 +%H:%M)–$(TZ=UTC date -d @1797976800 +%H:%M)" "$lo"
expect_has "brightness: on battery, no window known" "25% on battery" "$lo"
expect_lacks "brightness: no raw Unix times" "1797976800" "$lo"
expect_has "brightness: odd data falls back to JSON" '{"percent":"high"}' "$lo"
expect_has "brightness verbose keeps the raw data" '"window_end":1797976800' "$(al_logs -v)"
expect "brightness: the window uses the local timezone" "1% on AC, window $(TZ=Asia/Tokyo date -d @1797919200 +%H:%M)–$(TZ=Asia/Tokyo date -d @1797976800 +%H:%M)" "$(XDG_STATE_HOME="$al" TZ=Asia/Tokyo aos hypr logs --color never | sed -n 4p | sed 's/.*brightness  //')"
rm -rf "$al"

# ---- logs on a real terminal ------------------------------------------------
# Everything above runs piped. A terminal takes different paths (colour on by
# default, the width read from the terminal), and those once failed silently.
if command -v script >/dev/null 2>&1; then
  ptyout() { XDG_STATE_HOME="$fmt" script -qec "$1" /dev/null 2>&1 | tr -d '\r'; }
  fmt="$(mktemp -d)"; mkdir -p "$fmt/hypr"
  cat >"$fmt/hypr/alexos.jsonl" <<'EOF'
{"ts":"2026-12-22T03:00:00","level":"debug","path":"ipc.power.source>events.powerChange>display.configure>display.apply","msg":"applied","data":{"applied":0,"dryrun":false,"planned":1,"skipped":0,"unchanged":1}}
{"ts":"2026-12-22T03:00:03","level":"info","path":"ipc.power.source","msg":"called","data":{"args":["ac","battery","something-long","more-padding-here"],"ok":true}}
EOF
  out="$(ptyout 'aos hypr logs')"
  expect "a terminal gets output at all" "2" "$(printf '%s\n' "$out" | wc -l)"
  expect_has "a terminal gets colour by default" "${esc}[" "$out"
  expect_has "a terminal gets the summary" "applied 0 of 1, 1 unchanged" "$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g')"
  out="$(ptyout 'stty cols 50; aos hypr logs')"
  stripped="$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g')"
  expect "a terminal's width is read and respected" "0" "$(printf '%s\n' "$stripped" | awk '{ if (length($0) > 50) n++ } END { print n + 0 }')"
  expect_has "and a cut line says so" "…" "$stripped"
  expect "COLUMNS wins when exported" "0" "$(ptyout 'COLUMNS=40 aos hypr logs' | sed 's/\x1b\[[0-9;]*m//g' | awk '{ if (length($0) > 40) n++ } END { print n + 0 }')"
  expect "no terminal width: nothing is cut" "2" "$(ptyout 'stty cols 0; aos hypr logs' | wc -l)"
  expect_has "terminal --verbose" "ipc.power.source>events.powerChange>display.configure>display.apply" "$(ptyout 'aos hypr logs -v' | sed 's/\x1b\[[0-9;]*m//g')"
  rm -rf "$fmt"
else
  echo "script(1) not found: skipping the terminal tests"
fi

# ---- colour ----------------------------------------------------------------

esc=$'\033'
plain="$(aos hypr logs)"
expect_lacks "piped output has no colour by default" "$esc" "$plain"
coloured="$(aos hypr logs --color always)"
expect_has "logs --color always colours output" "${esc}[" "$coloured"
expect_has "an error is bold red" "${esc}[1;31m" "$coloured"
expect_has "a warning is yellow" "${esc}[33m" "$coloured"
stripped="$(printf '%s\n' "$coloured" | sed 's/\x1b\[[0-9;]*m//g')"
expect "colour only adds codes: stripped output equals plain output" "$plain" "$stripped"
expect_lacks "NO_COLOR is honoured by auto" "$esc" "$(NO_COLOR=1 aos hypr logs --color auto)"
expect_lacks "--color never wins" "$esc" "$(aos hypr logs --color never)"
expect_lacks "--raw is never coloured" "$esc" "$(aos hypr logs -r --color always)"
aos hypr logs --color sometimes >/dev/null 2>&1; expect "logs rejects a bad --color" "2" "$?"

plain_explain="$(aos hypr explain workspaces.apply)"
coloured_explain="$(aos hypr explain workspaces.apply --color always)"
expect_has "explain colours its messages" "${esc}[36m" "$coloured_explain"
expect_has "explain colours what was applied" "${esc}[32m" "$coloured_explain"
expect "explain: stripped colour equals plain" "$plain_explain" "$(printf '%s\n' "$coloured_explain" | sed 's/\x1b\[[0-9;]*m//g')"

aos hypr debug set 'workspaces.*' debug >/dev/null
aos hypr debug set workspaces.apply dryrun skip=bind >/dev/null
plain_rules="$(aos hypr debug list)"
coloured_rules="$(aos hypr debug list --color always)"
expect_has "debug list colours dryrun" "${esc}[35m" "$coloured_rules"
expect_has "debug list colours the level" "${esc}[36m" "$coloured_rules"
expect "debug list: stripped colour equals plain" "$plain_rules" "$(printf '%s\n' "$coloured_rules" | sed 's/\x1b\[[0-9;]*m//g')"
aos hypr debug clear >/dev/null


# ---- ipc: the caller side, against a stub hyprctl ----------------------------

cat >"$state/hypr/ipc.json" <<'EOF'
{"automation.pause":{"description":"Stop the automation","args":[{"name":"what","choices":["brightness","power","all"]},{"name":"duration","optional":true}]},"monitors.refresh":{"description":"Plan again now","args":[]},"monitors.set":{"description":"Save a monitor","args":[{"name":"monitor"},{"name":"option","optional":true,"rest":true}]},"ping":{"description":"Pong","args":[]},"power.source":{"description":"The power source changed","args":[{"name":"source","choices":["ac","battery"]}]}}
EOF

stub="$state/stubbin"
mkdir -p "$stub"
cat >"$stub/hyprctl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$IPC_STUB_LOG"
# Like the real config, which logs while it runs.
[ -n "${IPC_STUB_WRITE:-}" ] && printf '%s\n' "$IPC_STUB_WRITE" >> "$XDG_STATE_HOME/hypr/alexos.jsonl"
printf '%s\n' "$IPC_STUB_REPLY"
[ "$IPC_STUB_REPLY" = ok ] && exit 0
exit 7
EOF
chmod +x "$stub/hyprctl"
export IPC_STUB_LOG="$state/hyprctl.log"
export HYPRLAND_INSTANCE_SIGNATURE=stub

called() { cat "$IPC_STUB_LOG" 2>/dev/null; }

: >"$IPC_STUB_LOG"; IPC_STUB_REPLY=ok PATH="$stub:$PATH" aos hypr ipc call ping; rc=$?
expect "ipc call succeeds silently" "0" "$rc"
expect "ipc call builds one Lua expression" "eval AosIpc('ping')" "$(called)"

: >"$IPC_STUB_LOG"; IPC_STUB_REPLY=ok PATH="$stub:$PATH" aos hypr ipc call power.source battery
expect "ipc call passes arguments, quoted" "eval AosIpc('power.source','battery')" "$(called)"

: >"$IPC_STUB_LOG"; out="$(IPC_STUB_REPLY='error: ipc: unknown call "x" (known: ping)' PATH="$stub:$PATH" aos hypr ipc call nothing 2>&1)"; rc=$?
expect "a rejection from the config is a failure" "1" "$rc"
expect "the config's message reaches the caller, exactly" 'aos hypr ipc: ipc: unknown call "x" (known: ping)' "$out"

for bad in "Bad" "has space" "../x" "x;y" ""; do
  : >"$IPC_STUB_LOG"
  PATH="$stub:$PATH" aos hypr ipc call "$bad" >/dev/null 2>&1; rc=$?
  expect "ipc call rejects the name [$bad] before calling" "2:" "$rc:$(called)"
done
# shellcheck disable=SC2016  # the dollar sign is the point: unsafe characters
for bad in "a'b" "a b" 'a"b' 'a$(x)' 'a;b' 'a\b'; do
  : >"$IPC_STUB_LOG"
  PATH="$stub:$PATH" aos hypr ipc call ping "$bad" >/dev/null 2>&1; rc=$?
  expect "ipc call rejects the argument [$bad] before calling" "2:" "$rc:$(called)"
done
PATH="$stub:$PATH" aos hypr ipc call >/dev/null 2>&1; expect "ipc call needs a name" "2" "$?"

: >"$IPC_STUB_LOG"; IPC_STUB_REPLY=ok PATH="$stub:$PATH" aos hypr ipc call automation.pause brightness 30m
expect "ipc call passes an optional argument on" "eval AosIpc('automation.pause','brightness','30m')" "$(called)"

# -v: ok, then the records the call produced (and only those)
rec='{"ts":"2026-12-22T09:00:00","level":"info","path":"ipc.ping","msg":"pong-from-call"}'
: >"$IPC_STUB_LOG"
out="$(IPC_STUB_REPLY=ok IPC_STUB_WRITE="$rec" PATH="$stub:$PATH" aos hypr ipc call -v ping 2>&1)"; rc=$?
expect "ipc call -v succeeds" "0" "$rc"
expect "ipc call -v prints ok first" "ok" "$(printf '%s\n' "$out" | head -1)"
expect_has "ipc call -v shows what the call logged" "pong-from-call" "$out"
expect_lacks "ipc call -v leaves out records from before" "boom" "$out"
expect "ipc call -v still calls the entry point" "eval AosIpc('ping')" "$(called)"
out="$(IPC_STUB_REPLY=ok IPC_STUB_WRITE="$rec" PATH="$stub:$PATH" aos hypr ipc call ping 2>&1)"
expect "ipc call without -v stays silent" "" "$out"
out="$(IPC_STUB_REPLY=ok PATH="$stub:$PATH" aos hypr ipc call --verbose ping 2>&1)"
expect_has "ipc call -v says when nothing was logged" "logged nothing" "$out"
out="$(IPC_STUB_REPLY='error: ipc: unknown call' IPC_STUB_WRITE="$rec" PATH="$stub:$PATH" aos hypr ipc call -v ping 2>&1)"; rc=$?
expect "ipc call -v keeps the failure exit" "1" "$rc"
expect_lacks "ipc call -v prints no ok on failure" "ok" "$out"
PATH="$stub:$PATH" aos hypr ipc call -v >/dev/null 2>&1; expect "ipc call -v still needs a name" "2" "$?"

out="$(aos hypr ipc list --color never)"
expect_has "ipc list shows the entry points" "power.source" "$out"
expect_has "ipc list shows the choices" "<ac|battery>" "$out"
expect_has "ipc list shows the description" "The power source changed" "$out"
expect "ipc list is sorted by name" "automation.pause" "$(printf '%s\n' "$out" | head -1 | awk '{print $1}')"
expect_has "ipc list marks an argument that repeats" "<monitor> [option]..." "$out"
expect_has "ipc list shows an optional argument in brackets" "<brightness|power|all> [duration]" "$out"
# the description column lines up whatever the argument column holds
cols="$(printf '%s\n' "$out" | awk '{ print index($0, "Stop the automation") "," index($0, "Plan again now") "," index($0, "Pong") "," index($0, "The power source changed") }')"
expect "ipc list lines the descriptions up in one column" "1" "$(printf '%s\n' "$cols" | tr ',' '\n' | grep -v '^0$' | sort -u | wc -l)"
expect "ipc list: stripped colour equals plain" "$out" "$(aos hypr ipc list --color always | sed 's/\x1b\[[0-9;]*m//g')"
expect_has "ipc list colours when asked" "${esc}[1m" "$(aos hypr ipc list --color always)"

rm "$state/hypr/ipc.json"
aos hypr ipc list >/dev/null 2>&1; expect "ipc list without a registry fails clearly" "1" "$?"

# ---- relink: on and off in a throwaway home ------------------------------------

relink_script="modules/hyprland/bin/dev-relink.sh"
rl="$state/relink"
rl_world() {
  rm -rf "$rl"
  mkdir -p "$rl/cfg/hypr/events" "$rl/st" "$rl/wt/events" "$rl/wt/core"
  : >"$rl/wt/binds.lua"; : >"$rl/wt/events/init.lua"; : >"$rl/wt/core/ipc.lua"
  ln -s /nix/store/old-lua/binds.lua "$rl/cfg/hypr/binds.lua"
  ln -s /nix/store/old-lua/events/init.lua "$rl/cfg/hypr/events/init.lua"
  ln -s /nix/store/old-host/host.lua "$rl/cfg/hypr/host.lua"
}
relink() { XDG_CONFIG_HOME="$rl/cfg" XDG_STATE_HOME="$rl/st" bash "$relink_script" "$@" 2>&1; }
at() { readlink "$rl/cfg/hypr/$1" 2>/dev/null || echo "(none)"; }

rl_world
out="$(relink on "$rl/wt")"; rc=$?
expect "relink on succeeds" "0" "$rc"
expect "relink on links a file into the checkout" "$rl/wt/binds.lua" "$(at binds.lua)"
expect "relink on adds a file the checkout has and the config lacks" "$rl/wt/core/ipc.lua" "$(at core/ipc.lua)"
expect "relink on leaves host.lua alone without HOST_LUA" "/nix/store/old-host/host.lua" "$(at host.lua)"
relink on "$rl/wt" >/dev/null; expect "relink on twice is refused" "1" "$?"

out="$(relink off)"
expect "relink off puts back the store link" "/nix/store/old-lua/binds.lua" "$(at binds.lua)"
expect "relink off removes what it added" "(none)" "$(at core/ipc.lua)"
expect "relink off removes the directory it created" "no" "$([ -d "$rl/cfg/hypr/core" ] && echo yes || echo no)"
expect_has "relink off says what it restored" "restored: 3" "$out"
expect "relink off removes the state" "no" "$([ -e "$rl/st/hypr-relink/state.tsv" ] && echo yes || echo no)"
expect_has "relink off with no state says so" "nothing to undo" "$(relink off)"

# After a switch or a boot Hjem has replaced the links: off must not undo the newer ones.
rl_world
relink on "$rl/wt" >/dev/null
ln -sfn /nix/store/new-lua/binds.lua "$rl/cfg/hypr/binds.lua"
rm -f "$rl/cfg/hypr/core/ipc.lua"; ln -s /nix/store/new-lua/core/ipc.lua "$rl/cfg/hypr/core/ipc.lua"
out="$(relink off)"
expect "relink off leaves a link that was replaced since" "/nix/store/new-lua/binds.lua" "$(at binds.lua)"
expect "relink off does not remove an added file that was replaced" "/nix/store/new-lua/core/ipc.lua" "$(at core/ipc.lua)"
expect "relink off still undoes the ones that are still ours" "/nix/store/old-lua/events/init.lua" "$(at events/init.lua)" 
expect_has "relink off says what it left" "left alone: 2" "$out"

# host.lua through HOST_LUA, and a replaced one
rl_world
: >"$rl/built-host.lua"
HOST_LUA="$rl/built-host.lua" relink on "$rl/wt" >/dev/null
expect "relink on points host.lua at HOST_LUA" "$rl/built-host.lua" "$(at host.lua)"
relink off >/dev/null
expect "relink off restores host.lua" "/nix/store/old-host/host.lua" "$(at host.lua)"
rl_world
HOST_LUA="$rl/built-host.lua" relink on "$rl/wt" >/dev/null
ln -sfn /nix/store/new-host/host.lua "$rl/cfg/hypr/host.lua"
relink off >/dev/null
expect "relink off leaves a host.lua that was replaced since" "/nix/store/new-host/host.lua" "$(at host.lua)"

# a state file from before the fourth column existed
rl_world
mkdir -p "$rl/st/hypr-relink"
printf 'src=%s\n' "$rl/wt" >"$rl/st/hypr-relink/src"
printf 'relink\tbinds.lua\t/nix/store/old-lua/binds.lua\nrelink\tevents/init.lua\t/nix/store/old-lua/events/init.lua\n' >"$rl/st/hypr-relink/state.tsv"
ln -sfn "$rl/wt/binds.lua" "$rl/cfg/hypr/binds.lua"
ln -sfn /nix/store/new-lua/events/init.lua "$rl/cfg/hypr/events/init.lua"
relink off >/dev/null
expect "old state file: a link still in the checkout is restored" "/nix/store/old-lua/binds.lua" "$(at binds.lua)"
expect "old state file: a replaced link is left" "/nix/store/new-lua/events/init.lua" "$(at events/init.lua)"

rl_world
rm "$rl/cfg/hypr/binds.lua"; echo local >"$rl/cfg/hypr/binds.lua"
out="$(relink on "$rl/wt")"; rc=$?
expect "relink on refuses a real file" "1" "$rc"
expect "relink on changes nothing when it refuses" "no" "$([ -e "$rl/st/hypr-relink/state.tsv" ] && echo yes || echo no)"

# `on` created no directory: off must still finish and drop its state (a grep with
# no match used to end the script under pipefail, leaving the state behind).
rl_world
rm -f "$rl/wt/core/ipc.lua"; rmdir "$rl/wt/core"
relink on "$rl/wt" >/dev/null
out="$(relink off)"; rc=$?
expect "relink off with no created directories succeeds" "0" "$rc"
expect "relink off with no created directories drops the state" "no" "$([ -e "$rl/st/hypr-relink/state.tsv" ] && echo yes || echo no)"

# ---- status, in a fake world -----------------------------------------------------

sstub="$state/statusbin"
mkdir -p "$sstub"
cat >"$sstub/hyprctl" <<'EOF'
#!/bin/sh
case "$1" in
  version) [ -n "$ST_HANG" ] && sleep 10; echo '{"version":"0.57.2"}' ;;
  configerrors) printf '%s' "$ST_ERRORS" ;;
  monitors)
    one='[{"name":"eDP-1","width":1920,"height":1080,"refreshRate":143.99899291992188,"scale":1.0,"x":0,"y":0}]'
    echo "${ST_MONITORS:-$one}" ;;
esac
EOF
cat >"$sstub/systemctl" <<'EOF'
#!/bin/sh
case "$*" in
  *ActiveState*) echo "${ST_TIMER:-active}" ;;
  *NextElapse*) echo "Wed 2026-12-23 00:00:00 GMT" ;;
esac
EOF
cat >"$sstub/powerprofilesctl" <<'EOF'
#!/bin/sh
echo performance
EOF
chmod +x "$sstub"/*

now_ts() { date +%Y-%m-%dT%H:%M:%S; }
w="$state/world"
st_world() {
  rm -rf "$w"
  mkdir -p "$w/cfg/hypr/events" "$w/st/hypr" "$w/run/hypr/stub" "$w/ps/AC0" "$w/ps/BAT0"
  # Links into the store must resolve, or status rightly calls them broken.
  ln -s "$AOS/bin/aos" "$w/cfg/hypr/binds.lua"
  ln -s "$AOS/bin/aos" "$w/cfg/hypr/events/init.lua"
  ln -s "$AOS/bin/aos" "$w/cfg/hypr/host.lua"
  # the session starts, then the config loads and publishes its registry
  cp "$state/hypr/ipc.json.keep" "$w/st/hypr/ipc.json" 2>/dev/null || echo '{"ping":{"description":"p","args":[]}}' >"$w/st/hypr/ipc.json"
  printf '{"ts":"%s","level":"debug","path":"brightness.update","msg":"brightness","data":{"percent":42,"on_AC":true}}\n' "$(now_ts)" >"$w/st/hypr/alexos.jsonl"
  echo Mains >"$w/ps/AC0/type"; echo 1 >"$w/ps/AC0/online"
  echo Battery >"$w/ps/BAT0/type"; echo 80 >"$w/ps/BAT0/capacity"
}
status() {
  XDG_CONFIG_HOME="$w/cfg" XDG_STATE_HOME="$w/st" XDG_RUNTIME_DIR="$w/run" AOS_HYPR_POWER_SUPPLY="$w/ps" \
    PATH="$sstub:$PATH" aos hypr status --color never "$@" 2>&1
}

st_world
out="$(status)"; rc=$?
expect "status: a healthy world exits 0" "0" "$rc"
expect_has "status: healthy says all fine" "all fine" "$out"
expect_has "status: session answers" "Hyprland 0.57.2, answering" "$out"
expect_has "status: no config errors" "no config errors" "$out"
expect_has "status: shows when the config loaded" "last loaded at" "$out"
expect_has "status: links from the store" "3 file(s) linked, all from the store" "$out"
expect_has "status: power source, battery and profile" "on AC, battery 80%, profile performance" "$out"
expect_has "status: last brightness" "last set to 42%" "$out"
expect_has "status: the prune timer" "daily timer active" "$out"
expect_has "status: monitors, rounded" "eDP-1  1920x1080@144  scale 1  at 0,0" "$out"
expect_lacks "status: no colour when told not to" "$esc" "$out"
expect_has "status: colour when asked" "${esc}[" "$(status --color always)"

st_world; touch -d '1 hour ago' "$w/st/hypr/ipc.json"; touch -d '3 hours ago' "$w/run/hypr/stub"
# birth time cannot be set: make the session newer than the registry instead
rm -rf "$w/run/hypr/stub"; sleep 1; mkdir -p "$w/run/hypr/stub"
out="$(status)"; rc=$?
expect "status: a registry older than the session is a failure" "1" "$rc"
expect_has "status: says the config has not loaded" "the config has not loaded" "$out"

st_world; rm "$w/st/hypr/ipc.json"
out="$(status)"; rc=$?
expect "status: no registry is a failure" "1" "$rc"
expect_has "status: says why" "has Hyprland loaded this config?" "$out"

st_world
out="$(ST_ERRORS=$'Config error in file x.lua at line 3: boom\nsecond' status)"; rc=$?
expect "status: config errors are a failure" "1" "$rc"
expect_has "status: shows the first error" "boom" "$out"
expect_has "status: counts the rest" "1 more" "$out"

st_world
out="$(ST_HANG=1 status)"; rc=$?
expect "status: a hung compositor is a failure" "1" "$rc"
expect_has "status: says frozen" "does not answer" "$out"

st_world; ln -s /nix/store/aaa-lua/gone.lua "$w/cfg/hypr/gone.lua"; rm -f "$w/cfg/hypr/gone.lua"; ln -s "$w/nowhere/x.lua" "$w/cfg/hypr/x.lua"
out="$(status)"; rc=$?
expect "status: a broken link is a failure" "1" "$rc"
expect_has "status: names the broken link" "x.lua" "$out"

st_world; ln -sfn "$w/checkout/binds.lua" "$w/cfg/hypr/binds.lua"; mkdir -p "$w/checkout"; : >"$w/checkout/binds.lua"
out="$(status)"; rc=$?
expect "status: a hand link is only a warning" "0" "$rc"
expect_has "status: warns about links outside the store" "outside the store" "$out"

st_world; mkdir -p "$w/st/hypr-relink"; echo "src=$w/checkout" >"$w/st/hypr-relink/src"; : >"$w/st/hypr-relink/state.tsv"
out="$(status)"
expect_has "status: stale relink state is spotted" "nothing points at the checkout any more" "$out"
expect_has "status: and says off is safe" "relink off is safe" "$out"
mkdir -p "$w/checkout/events"; : >"$w/checkout/binds.lua"; : >"$w/checkout/events/init.lua"
ln -sfn "$w/checkout/binds.lua" "$w/cfg/hypr/binds.lua"; ln -sfn "$w/checkout/events/init.lua" "$w/cfg/hypr/events/init.lua"
out="$(status)"
expect_has "status: a relink that is in place is info, not a warning" "relinked by aos hypr dev" "$out"
expect_lacks "status: no warning for it" "warning(s)" "$out"
ln -sfn "$AOS/bin/aos" "$w/cfg/hypr/events/init.lua"
ln -sfn "$AOS/bin/aos" "$w/cfg/hypr/other.lua"
out="$(status)"
expect_has "status: a relink that partly reverted is a warning" "went back to the store" "$out"

st_world; echo "plain.lua text" >"$w/cfg/hypr/plain.lua"
expect_has "status: real .lua files are noticed" "real files, not links" "$(status)"

st_world; printf 'workspaces.*  debug\n' >"$w/st/hypr/debug"
out="$(status)"
expect_has "status: debug rules are info" "1 rule(s) set" "$out"
expect_lacks "status: plain debug rules are not a warning" "dry-run" "$out"
printf 'workspaces.apply  debug dryrun\n' >"$w/st/hypr/debug"
out="$(status)"
expect_has "status: a dry-run rule is a warning" "planned changes are not being applied" "$out"
printf '# only a comment\n\n' >"$w/st/hypr/debug"
expect_has "status: comments are not rules" "no debug rules" "$(status)"

st_world; printf '{"ts":"%s","level":"error","path":"x","msg":"boom"}\n' "$(now_ts)" >>"$w/st/hypr/alexos.jsonl"
out="$(status)"; rc=$?
expect_has "status: recent errors in the log are a warning" "1 error(s), 0 warning(s)" "$out"
expect "status: and not a failure" "0" "$rc"
st_world; printf '{"ts":"2020-01-01T00:00:00","level":"error","path":"x","msg":"old"}\nnot json\n' >>"$w/st/hypr/alexos.jsonl"
expect_has "status: old errors and junk lines do not count" "no errors or warnings in the last hour" "$(status)"

# the marker `logs --since-last` leaves: status counts only what is newer
st_world
printf '{"ts":"%s","level":"error","path":"x","msg":"boom"}\n{"ts":"%s","level":"warn","path":"x","msg":"hmm"}\n' "$(now_ts)" "$(now_ts)" >>"$w/st/hypr/alexos.jsonl"
expect_has "status: unseen errors and warnings are counted (no marker: last hour)" "1 error(s), 1 warning(s) in the last hour" "$(status)"
XDG_STATE_HOME="$w/st" aos hypr logs --since-last --color never >/dev/null 2>&1
out="$(status)"
expect_has "status: after looking with --since-last, nothing is unseen" "no unseen errors or warnings" "$out"
expect_lacks "status: and no warning for the log" "1 error(s)" "$out"
before="$(cat "$w/st/hypr/logs-seen")"; status >/dev/null
expect "status never moves the marker" "$before" "$(cat "$w/st/hypr/logs-seen")"
sleep 1; printf '{"ts":"%s","level":"error","path":"x","msg":"again"}\n' "$(now_ts)" >>"$w/st/hypr/alexos.jsonl"
expect_has "status: a record after the marker is unseen" "1 error(s), 0 warning(s) not seen yet" "$(status)"
echo "garbage" >"$w/st/hypr/logs-seen"
expect_has "status: a broken marker is ignored (last hour)" "in the last hour" "$(status)"

st_world
expect_has "status: no sun times yet is info, not a warning" "no sun times for today yet" "$(status)"
expect_lacks "status: and not a warning" "warning(s)" "$(status)"
printf '{"date":"%s","sunrise":%s,"sunset":%s,"tried":1}\n' "$(date +%F)" "$(date -d 07:51 +%s)" "$(date -d 15:53 +%s)" >"$w/st/hypr/sun.json"
expect_has "status: today's sun times are shown" "sunrise 07:51, sunset 15:53" "$(status)"
printf '{"tried":%s,"error":"no answer from api.sunrise-sunset.org"}\n' "$(date +%s)" >"$w/st/hypr/sun.json"
out="$(status)"
expect_has "status: a failing lookup is a warning that says what window applies" "default 06:00-22:00" "$out"
expect_has "status: and how to see why" "aos hypr sun fetch --force" "$out"
printf '{"date":"2000-01-01","sunrise":1,"sunset":2,"tried":1}\n' >"$w/st/hypr/sun.json"
expect_has "status: yesterday's times do not count" "no sun times for today yet" "$(status)"
rm -f "$w/st/hypr/sun.json"

st_world
printf '{"id":"1-2","deadline":%s,"previous":null,"summary":"DP-1 scale=1.5"}\n' "$(( $(date +%s) + 7 ))" >"$w/st/hypr/monitor-pending.json"
out="$(status)"
expect_has "status: a change waiting to be confirmed is a warning that says what and how to keep it" "DP-1 scale=1.5), undone in" "$out"
expect_has "status: and the command" "aos hypr monitor keep" "$out"
rm -f "$w/st/hypr/monitor-pending.json"
expect_lacks "status: nothing waiting, no confirm row" "waiting to be confirmed" "$(status)"

st_world
expect_has "status: an inactive prune timer is a warning" "timer is inactive" "$(ST_TIMER=inactive status)"

st_world
expect_has "status: no automation file means it is running" "follow the automation" "$(status)"
future=$(( $(date +%s) + 3600 ))
printf '{"brightness":{"paused":false},"power":{"paused":true,"since":1,"until":%s}}\n' "$future" >"$w/st/hypr/automation.json"
out="$(status)"; rc=$?
expect_has "status: a timed pause is shown with its end" "paused: power until $(date -d "@$future" +%H:%M)" "$out"
expect_lacks "status: a timed pause is not a warning" "warning(s)" "$out"
expect "status: a pause is not a failure" "0" "$rc"
printf '{"brightness":{"paused":true,"since":1},"power":{"paused":false}}\n' >"$w/st/hypr/automation.json"
out="$(status)"
expect_has "status: a pause with no end is a warning" "paused: brightness until resumed" "$out"
expect_has "status: and says how to end it" "automation.resume all" "$out"
printf '{"brightness":{"paused":true,"since":1,"until":5},"power":{"paused":false}}\n' >"$w/st/hypr/automation.json"
expect_has "status: a pause whose time has passed is not a pause" "follow the automation" "$(status)"
printf '{"brightness": tru' >"$w/st/hypr/automation.json"
expect_has "status: a broken file is a warning" "is not valid JSON: the config ignores it" "$(status)"

st_world; echo 0 >"$w/ps/AC0/online"
expect_has "status: on battery" "on battery, battery 80%" "$(status)"

st_world
out="$(ST_MONITORS='[{"name":"eDP-1","width":1920,"height":1080,"refreshRate":60.0,"scale":1.5,"x":0,"y":0},{"name":"DP-1","width":2560,"height":1440,"refreshRate":59.95,"scale":1.0,"x":1920,"y":0}]' status)"
expect_has "status: lists every monitor" "DP-1  2560x1440@59.95  scale 1  at 1920,0" "$out"
expect_has "status: scales shown" "scale 1.5" "$out"
out="$(ST_MONITORS='[]' status)"; rc=$?
expect "status: no monitors is a failure" "1" "$rc"

st_world
out="$(env -u HYPRLAND_INSTANCE_SIGNATURE XDG_CONFIG_HOME="$w/cfg" XDG_STATE_HOME="$w/st" XDG_RUNTIME_DIR="$w/empty" AOS_HYPR_POWER_SUPPLY="$w/ps" PATH="$sstub:$PATH" aos hypr status --color never 2>&1)"; rc=$?
expect "status: no session is a failure" "1" "$rc"
expect_has "status: says no session" "no running Hyprland session" "$out"

aos hypr status --bogus >/dev/null 2>&1; expect "status rejects an unknown option" "2" "$?"
expect_has "status --help explains the levels" "FAIL" "$(aos hypr status --help)"

# ---- monitor: list, set, save, reset, against a stub hyprctl -----------------------

mstub="$state/monitorbin"
mkdir -p "$mstub"
cat >"$mstub/hyprctl" <<'EOF'
#!/bin/sh
case "$1" in
  monitors) cat "$MON_JSON" ;;
  reload) echo reload >> "$MON_LOG" ;;
  eval)
    printf 'eval %s\n' "$2" >> "$MON_LOG"
    line="$(head -n 1 "$MON_REPLIES" 2>/dev/null)"
    [ -n "$line" ] || line=ok
    tail -n +2 "$MON_REPLIES" > "$MON_REPLIES.next" 2>/dev/null && mv "$MON_REPLIES.next" "$MON_REPLIES"
    printf '%b\n' "$line"
    [ "$line" = ok ] && exit 0
    exit 7 ;;
esac
EOF
chmod +x "$mstub/hyprctl"

mw="$state/mworld"
mkdir -p "$mw/st/hypr"
export MON_JSON="$mw/monitors.json" MON_LOG="$mw/calls.log" MON_REPLIES="$mw/replies"
cat >"$MON_JSON" <<'EOF'
[{"name":"eDP-1","description":"BOE laptop","width":1920,"height":1080,"refreshRate":143.99899291992188,"scale":1.0,"x":0,"y":0},
 {"name":"DP-1","description":"Dell U2720Q","width":2560,"height":1440,"refreshRate":59.95,"scale":1.25,"x":1920,"y":0}]
EOF

mon() { XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" aos hypr monitor "$@" 2>&1; }
mcalls() { cat "$MON_LOG" 2>/dev/null; }
mreset() { : >"$MON_LOG"; : >"$MON_REPLIES"; }

mreset
rm -f "$mw/st/hypr/monitors.json"
out="$(mon list --color never)"
squeezed="$(printf '%s\n' "$out" | tr -s ' ')"
expect_has "monitor list: each monitor, rounded" "eDP-1 1920x1080@144 scale 1 at 0,0" "$squeezed"
expect_has "monitor list: the second monitor and its scale" "DP-1 2560x1440@59.95 scale 1.25 at 1920,0" "$squeezed"
expect "monitor list: the columns line up" "1" "$(printf '%s\n' "$out" | grep -E '^  (eDP|DP)-1' | awk '{ print index($0, "at ") }' | sort -u | wc -l | tr -d ' ')"
expect_has "monitor list: shows the description" "Dell U2720Q" "$out"
expect_has "monitor list: nothing saved" "nothing saved for these monitors: placed automatically" "$out"
expect_lacks "monitor list: no saved line when nothing is saved" "saved:" "$out"

cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"monitors":{"Dell U2720Q":{"mode":"2560x1440@60","scale":1.25}},
 "setups":[{"members":["BOE laptop","Dell U2720Q"],"layout":{"BOE laptop":{"position":"0,0","rank":1},"Dell U2720Q":{"position":"right-of:BOE laptop","rank":2}}}]}
EOF
out="$(mon list --color never)"
expect_has "monitor list: an exact setup" "saved for exactly these monitors" "$out"
expect_has "monitor list: the monitor's saved mode and scale, with its position in ports" "saved: mode=2560x1440@60 scale=1.25 position=right-of:eDP-1 rank=2" "$out"
expect_has "monitor list: the other monitor's saved place" "saved: position=0,0 rank=1" "$out"
expect_lacks "monitor list: no colour when told not to" "$esc" "$out"
expect_has "monitor list: colour when asked" "${esc}[" "$(mon list --color always)"

# --json is what the Noctalia panel reads: the same facts as the text view
js="$(XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" aos hypr monitor list --json 2>/dev/null)"
expect "monitor list --json: is one JSON object" "object" "$(jq -r type <<<"$js")"
expect "monitor list --json: a monitor's port" "eDP-1" "$(jq -r '.monitors[0].name' <<<"$js")"
expect "monitor list --json: its geometry" "1920x1080 at 0,0" "$(jq -r '.monitors[0] | "\(.width)x\(.height) at \(.x),\(.y)"' <<<"$js")"
expect "monitor list --json: the refresh is rounded like the text view" "144" "$(jq -r '.monitors[0].refresh' <<<"$js")"
expect "monitor list --json: the second monitor's scale" "1.25" "$(jq -r '.monitors[1].scale' <<<"$js")"
expect "monitor list --json: the key the saved data is filed under" "Dell U2720Q" "$(jq -r '.monitors[1].key' <<<"$js")"
expect "monitor list --json: the modes it lists" "array" "$(jq -r '.monitors[0].modes | type' <<<"$js")"
empty="$(XDG_STATE_HOME="$mw/nothing" PATH="$mstub:$PATH" aos hypr monitor list --json 2>/dev/null)"
expect "monitor list --json: nothing saved means an empty saved object and setup none" "{} none" "$(jq -r '"\(.monitors[0].saved) \(.setup.how)"' <<<"$empty")"
expect "monitor list --json: prints nothing but the JSON" "0" "$(XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" aos hypr monitor list --json 2>&1 >/dev/null | wc -c | tr -d ' ')"
aos hypr monitor list --nonsense >/dev/null 2>&1; expect "monitor list: an unknown option exits 2" "2" "$?"

js="$(XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" aos hypr monitor list --json 2>/dev/null)"
expect "monitor list --json: a saved setup is exact" "exact 2 2" "$(jq -r '"\(.setup.how) \(.setup.have) \(.setup.total)"' <<<"$js")"
expect "monitor list --json: saved mode, scale, position in ports, and rank" "2560x1440@60 1.25 right-of:eDP-1 2" "$(jq -r '.monitors[1].saved | "\(.mode) \(.scale) \(.position) \(.rank)"' <<<"$js")"
expect "monitor list --json: the other monitor's saved place" "0,0 1" "$(jq -r '.monitors[0].saved | "\(.position) \(.rank)"' <<<"$js")"

cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"setups":[{"members":["BOE laptop"],"layout":{"BOE laptop":{"position":"0,0"}}}]}
EOF
expect_has "monitor list: a setup for some of them is the base" "using the one for 1 of 2, the rest go to the right" "$(mon list --color never)"
cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"setups":[{"members":["BOE laptop","Some other monitor"],"layout":{}}]}
EOF
expect_has "monitor list: a setup naming a monitor that is not here is not used" "placed automatically" "$(mon list --color never)"

# The config writes an empty table as [] : list must cope with that shape, which
# is what a real monitors.json has when nothing is saved per monitor
cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"monitors":[],"setups":[{"layout":{"BOE laptop":{"position":"0,0","rank":1},"Dell U2720Q":{"position":"right-of:BOE laptop","rank":2}},"members":["BOE laptop","Dell U2720Q"]}]}
EOF
out="$(mon list --color never)"
expect_lacks "monitor list: an empty monitors table written as [] is not an error" "jq:" "$out"
expect_has "monitor list: and the setup is still found" "saved for exactly these monitors" "$out"
cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"monitors":[],"setups":[{"layout":[],"members":["BOE laptop","Dell U2720Q"]}]}
EOF
out="$(mon list --color never)"
expect_lacks "monitor list: an empty layout written as [] is not an error" "jq:" "$out"
expect_has "monitor list: it is still a saved setup" "saved for exactly these monitors" "$out"
cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"monitors":[],"setups":[]}
EOF
expect_has "monitor list: nothing saved at all, in the written shape" "placed automatically" "$(mon list --color never)"

# a monitor that reports no description is shown, and found in the saved data, by its port
cat >"$MON_JSON" <<'EOF'
[{"name":"eDP-1","description":"BOE laptop","width":1920,"height":1080,"refreshRate":60.0,"scale":1.0,"x":0,"y":0},
 {"name":"HEADLESS-1","description":"","width":1920,"height":1080,"refreshRate":60.0,"scale":1.0,"x":1920,"y":0}]
EOF
cat >"$mw/st/hypr/monitors.json" <<'EOF'
{"setups":[{"members":["BOE laptop","port:HEADLESS-1"],"layout":{"BOE laptop":{"position":"0,0","rank":1},"port:HEADLESS-1":{"position":"right-of:BOE laptop","rank":2}}}]}
EOF
out="$(mon list --color never)"
expect_has "monitor list: a monitor with no description is matched by its port" "saved for exactly these monitors" "$out"
expect_has "monitor list: and its saved place is shown" "saved: position=right-of:eDP-1 rank=2" "$out"
cat >"$MON_JSON" <<'EOF'
[{"name":"eDP-1","description":"BOE laptop","width":1920,"height":1080,"refreshRate":143.99899291992188,"scale":1.0,"x":0,"y":0},
 {"name":"DP-1","description":"Dell U2720Q","width":2560,"height":1440,"refreshRate":59.95,"scale":1.25,"x":1920,"y":0}]
EOF

# set
mreset
out="$(mon set DP-1 --position right-of:eDP-1)"; rc=$?
expect "monitor set: succeeds" "0" "$rc"
expect "monitor set: --position becomes key=value in one call" "eval AosIpc('monitors.set','DP-1','position=right-of:eDP-1')" "$(mcalls)"
expect_has "monitor set: says what it saved" "saved: DP-1 position=right-of:eDP-1" "$out"
mreset
mon set DP-1 --mode 2560x1440@144 --scale 1.25 --rank 2 --position 0,0 >/dev/null
expect "monitor set: every flag, in order" "eval AosIpc('monitors.set','DP-1','mode=2560x1440@144','scale=1.25','rank=2','position=0,0')" "$(mcalls)"
mreset
mon set DP-1 scale=2 >/dev/null
expect "monitor set: key=value words pass straight through" "eval AosIpc('monitors.set','DP-1','scale=2')" "$(mcalls)"
mreset
mon set DP-1 --position left-of:eDP-1 --replace >/dev/null
expect "monitor set: --replace is resolve=replace" "eval AosIpc('monitors.set','DP-1','position=left-of:eDP-1','resolve=replace')" "$(mcalls)"
mreset
mon set DP-1 --position left-of:eDP-1 --insert >/dev/null
expect "monitor set: --insert is resolve=insert" "eval AosIpc('monitors.set','DP-1','position=left-of:eDP-1','resolve=insert')" "$(mcalls)"

mon set >/dev/null 2>&1; expect "monitor set needs a monitor" "2" "$?"
mon set --scale 2 >/dev/null 2>&1; expect "monitor set: a flag is not a monitor" "2" "$?"
mon set DP-1 --colour red >/dev/null 2>&1; expect "monitor set: an unknown flag is refused" "2" "$?"
mon set DP-1 --scale >/dev/null 2>&1; expect "monitor set: a flag with no value is refused" "2" "$?"
mreset
mon set DP-1 'scale=1;x' >/dev/null 2>&1; rc=$?
expect "monitor set: a word with characters that are not allowed is refused before any call" "1:" "$rc:$(mcalls)"

# a refusal is shown plainly
mreset
printf '%s\n' 'error: ipc: monitors.set: no monitor named DP-9 is connected (connected: eDP-1, DP-1)' >"$MON_REPLIES"
out="$(mon set DP-9 --scale 2)"; rc=$?
expect "monitor set: a refusal exits 1" "1" "$rc"
expect_has "monitor set: and says why" "no monitor named DP-9 is connected (connected: eDP-1, DP-1)" "$out"
expect_lacks "monitor set: without the layers of prefixes" "ipc: monitors.set" "$out"

# a conflict, with no terminal: shown, with the ways out, nothing retried
conflict='error: ipc: monitors.set: conflict: DP-1 already sits there, and DP-2 wants it (right-of:eDP-1)\nresolve=replace: DP-2 takes it; DP-1 moves to the far right\nresolve=insert: DP-2 takes it; DP-1 moves beside it (right-of:DP-2)\nor choose another place'
mreset
printf '%s\n' "$conflict" >"$MON_REPLIES"
out="$(mon set DP-2 --position right-of:eDP-1 </dev/null)"; rc=$?
expect "monitor set conflict, no terminal: fails" "1" "$rc"
expect_has "monitor set conflict: shows it" "conflict: DP-1 already sits there, and DP-2 wants it" "$out"
expect_has "monitor set conflict: names the ways out" "resolve=insert: DP-2 takes it" "$out"
expect "monitor set conflict, no terminal: one call, no retry" "1" "$(mcalls | wc -l | tr -d ' ')"
expect_lacks "monitor set conflict, no terminal: no question is asked" "Replace, insert, or cancel?" "$out"
# a script reads stdout: the conflict is an error, so it goes to stderr and stdout stays empty
mreset
printf '%s\n' "$conflict" >"$MON_REPLIES"
expect "monitor set conflict, no terminal: stdout is empty (the message is on stderr)" "" "$(XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" aos hypr monitor set DP-2 --position right-of:eDP-1 2>/dev/null </dev/null)"

# a conflict at a terminal: it asks
if command -v script >/dev/null 2>&1; then
  ask() { # ANSWER -> output; the calls are in the log
    mreset
    printf '%s\n' "$conflict" >"$MON_REPLIES"
    printf '%s\n' "$1" | XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" MON_JSON="$MON_JSON" MON_LOG="$MON_LOG" MON_REPLIES="$MON_REPLIES" timeout 30 script -qec 'aos hypr monitor set DP-2 --position right-of:eDP-1' /dev/null 2>&1 | tr -d '\r'
  }
  out="$(ask r)"
  expect_has "monitor set conflict at a terminal: asks" "Replace, insert, or cancel?" "$out"
  expect "monitor set conflict: r retries with resolve=replace" "2:resolve=replace" "$(mcalls | wc -l | tr -d ' '):$(mcalls | tail -1 | grep -o 'resolve=replace')"
  expect_has "monitor set conflict: and says it saved" "saved: DP-2" "$out"
  out="$(ask i)"
  expect "monitor set conflict: i retries with resolve=insert" "resolve=insert" "$(mcalls | tail -1 | grep -o 'resolve=insert')"
  out="$(ask c)"
  expect "monitor set conflict: c changes nothing" "1" "$(mcalls | wc -l | tr -d ' ')"
  expect_has "monitor set conflict: and says so" "nothing changed" "$out"
  out="$(ask x)"
  expect "monitor set conflict: anything else cancels" "1" "$(mcalls | wc -l | tr -d ' ')"
  mreset
  printf '%s\n' 'error: ipc: monitors.set: conflict: DP-1 already sits there, and DP-2 wants it (0,0)\nresolve=replace: DP-2 takes it; DP-1 moves to the far right\nor choose another place' >"$MON_REPLIES"
  out="$(printf 'i\n' | XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" MON_JSON="$MON_JSON" MON_LOG="$MON_LOG" MON_REPLIES="$MON_REPLIES" timeout 30 script -qec 'aos hypr monitor set DP-2 --position 0,0' /dev/null 2>&1 | tr -d '\r')"
  expect_has "monitor set conflict: insert is refused when it is not offered" "insert is not possible here" "$out"
  expect "monitor set conflict: and nothing is retried" "1" "$(mcalls | wc -l | tr -d ' ')"
  mreset
  printf '%s\n' "$conflict" >"$MON_REPLIES"
  out="$(printf 'r\n' | XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" MON_JSON="$MON_JSON" MON_LOG="$MON_LOG" MON_REPLIES="$MON_REPLIES" timeout 30 script -qec 'aos hypr monitor set DP-2 --position right-of:eDP-1 --replace' /dev/null 2>&1 | tr -d '\r')"
  expect "monitor set: with --replace already given it does not ask" "1" "$(mcalls | wc -l | tr -d ' ')"
else
  echo "script(1) not found: skipping the monitor prompt tests"
fi

# save and reset
mreset
out="$(mon save)"; rc=$?
expect "monitor save: calls monitors.save" "0:eval AosIpc('monitors.save')" "$rc:$(mcalls)"
expect_has "monitor save: says so" "saved the layout as it is now" "$out"
mreset
mon reset setup >/dev/null
expect "monitor reset setup" "eval AosIpc('monitors.reset','setup')" "$(mcalls)"
mreset
mon reset DP-1 >/dev/null
expect "monitor reset NAME" "eval AosIpc('monitors.reset','DP-1')" "$(mcalls)"
mon reset >/dev/null 2>&1; expect "monitor reset needs an argument" "2" "$?"
mreset
printf '%s\n' 'error: ipc: monitors.reset: nothing is saved for exactly these monitors' >"$MON_REPLIES"
out="$(mon reset setup)"; rc=$?
expect "monitor reset: a refusal exits 1" "1" "$rc"
expect_has "monitor reset: and says why" "nothing is saved for exactly these monitors" "$out"
mon bogus >/dev/null 2>&1; expect "monitor: an unknown command is refused" "2" "$?"
# ---- monitor set --confirm, keep, revert, pending -------------------------------------
# systemd-run and systemctl are stubs: they log what they were asked, and the test
# calls `revert` itself, as the timer would.
cat >"$mstub/systemd-run" <<'EOF'
#!/bin/sh
# Like the real one: a unit name that has been used is refused ("already loaded"),
# which is what happened with one fixed name for every change.
echo "systemd-run $*" >> "$SD_LOG"
[ -z "$SD_FAIL" ] || exit 1
for a in "$@"; do
  case "$a" in
    --unit=*)
      if grep -qx -- "$a" "$SD_LOG.units" 2>/dev/null; then echo "Unit already loaded" >&2; exit 1; fi
      echo "$a" >> "$SD_LOG.units" ;;
  esac
done
EOF
cat >"$mstub/systemctl" <<'EOF'
#!/bin/sh
echo "systemctl $*" >> "$SD_LOG"
EOF
chmod +x "$mstub/systemd-run" "$mstub/systemctl"
export SD_LOG="$mw/sd.log"
cf() { XDG_STATE_HOME="$mw/st" PATH="$mstub:$PATH" HYPRLAND_INSTANCE_SIGNATURE=test SD_FAIL="${SD_FAIL:-}" aos hypr monitor "$@" 2>&1; }
cfreset() { mreset; : >"$SD_LOG"; rm -f "$SD_LOG.units" "$mw/st/hypr/monitor-pending.json"; }
saved_file="$mw/st/hypr/monitors.json"

# a change with --confirm is applied, then waits
cfreset; printf '{"monitors":{"a":1}}\n' >"$saved_file"
out="$(cf set DP-1 --scale 1.5 --confirm 10)"; rc=$?
expect "set --confirm: exits 0" "0" "$rc"
expect_has "set --confirm: says it is waiting, and how to keep it" "aos hypr monitor keep" "$out"
expect_has "set --confirm: the change was still sent" "monitors.set" "$(mcalls)"
pf="$mw/st/hypr/monitor-pending.json"
expect "set --confirm: a pending file is written" "1" "$(test -f "$pf" && echo 1)"
expect "set --confirm: with the deadline ten seconds ahead" "10" "$(jq -r '.deadline - (now | floor)' "$pf" | awk '{ print ($1 >= 9 && $1 <= 10) ? 10 : $1 }')"
expect "set --confirm: remembering what was saved before" '{"monitors":{"a":1}}' "$(jq -r '.previous' "$pf" | jq -c .)"
expect_has "set --confirm: schedules the undo in 10 s" "--on-active=10s" "$(cat "$SD_LOG")"
expect_has "set --confirm: with a one second accuracy (systemd's default allows a minute late)" "--timer-property=AccuracySec=1s" "$(cat "$SD_LOG")"
expect_has "set --confirm: in a unit of its own, named after the change" "--unit=aos-hypr-monitor-revert-$(jq -r .id "$pf")" "$(cat "$SD_LOG")"
expect "set --confirm: the unit is recorded so keep can stop it" "aos-hypr-monitor-revert-$(jq -r .id "$pf")" "$(jq -r .unit "$pf")"
expect_has "set --confirm: the timer runs revert with this change's id" "monitor revert --id $(jq -r .id "$pf")" "$(cat "$SD_LOG")"
expect_has "pending: says what waits" "DP-1 scale=1.5" "$(cf pending)"
expect "pending --json: is one line with seconds_left" "1" "$(cf pending --json | jq -r '[.seconds_left >= 8 and .seconds_left <= 10] | map(select(.)) | length')"

# keep: confirm
unit_before="$(jq -r .unit "$pf")"
out="$(cf keep)"; rc=$?
expect "keep: exits 0" "0" "$rc"
expect "keep: removes the pending file" "" "$(test -f "$pf" && echo 1)"
expect_has "keep: stops that change's timer" "systemctl --user stop $unit_before.timer" "$(cat "$SD_LOG")"
cf keep >/dev/null; expect "keep with nothing waiting exits 1" "1" "$?"
expect "pending --json with nothing waiting is {}" "{}" "$(cf pending --json)"
cf pending >/dev/null; expect "pending with nothing waiting exits 1" "1" "$?"

# revert: undo
cfreset; printf '{"monitors":{"a":1}}\n' >"$saved_file"
cf set DP-1 --scale 1.5 --confirm 10 >/dev/null
printf '{"monitors":{"a":1,"DP-1":{"scale":1.5}}}\n' >"$saved_file" # what the set saved
id="$(jq -r .id "$pf")"
out="$(cf revert --id "$id")"; rc=$?
expect "revert: exits 0" "0" "$rc"
expect "revert: the saved monitors are as before" '{"monitors":{"a":1}}' "$(jq -c . "$saved_file")"
expect "revert: removes the pending file" "" "$(test -f "$pf" && echo 1)"
expect_has "revert: reloads the config so the old monitors apply" "reload" "$(mcalls)"

# nothing saved before: reverting removes the file
cfreset; rm -f "$saved_file"
cf set DP-1 --scale 1.5 --confirm 5 >/dev/null
expect "set --confirm with nothing saved before: previous is null" "null" "$(jq -c '.previous' "$pf")"
printf '{"monitors":{"DP-1":{"scale":1.5}}}\n' >"$saved_file"
cf revert >/dev/null
expect "revert: a file that did not exist before does not exist again" "" "$(test -f "$saved_file" && echo 1)"

# a stale timer does nothing
cfreset; printf '{"monitors":{"a":1}}\n' >"$saved_file"
cf set DP-1 --scale 1.5 --confirm 10 >/dev/null
: >"$MON_LOG"
cf revert --id "not-this-one" >/dev/null; rc=$?
expect "revert --id of an old timer: exits 0" "0" "$rc"
expect "revert --id of an old timer: touches nothing" "1" "$(test -f "$pf" && echo 1)"
expect "revert --id of an old timer: no reload" "" "$(mcalls)"
cf keep >/dev/null
cf revert --id "late" >/dev/null; expect "a timer that fires after keep is harmless" "0" "$?"
cf revert >/dev/null; expect "revert by hand with nothing waiting exits 1" "1" "$?"

# a second change while one waits: undo goes back to the last confirmed state
cfreset; printf '{"v":"confirmed"}\n' >"$saved_file"
cf set DP-1 --scale 1.5 --confirm 10 >/dev/null
first="$(jq -r .id "$pf")"
printf '{"v":"after first"}\n' >"$saved_file"
cf set DP-1 --scale 2 --confirm 10 >/dev/null
expect "second --confirm: the original state is kept, not the first change" '{"v":"confirmed"}' "$(jq -r '.previous' "$pf" | jq -c .)"
expect "second --confirm: a new id (the first timer is stale)" "1" "$([ "$(jq -r .id "$pf")" != "$first" ] && echo 1)"
expect "second --confirm: the first change's timer was stopped" "1" "$(grep -c "systemctl --user stop aos-hypr-monitor-revert-$first.timer" "$SD_LOG" | tr -d ' ')"
expect "second --confirm: two different unit names were used (one name would be refused)" "2" "$(sort -u "$SD_LOG.units" | wc -l | tr -d ' ')"
# the timer of the first change fires late: it must not undo the second
: >"$MON_LOG"; cf revert --id "$first" >/dev/null
expect "a late timer of the first change leaves the second change alone" "1" "$(test -f "$pf" && echo 1)"
expect "a late timer of the first change does not reload" "" "$(mcalls)"

# failures leave nothing waiting
cfreset; printf '{"v":1}\n' >"$saved_file"
printf 'conflict: taken. resolve=replace\n' >"$MON_REPLIES"
cf set DP-1 --position right-of:eDP-1 --confirm 10 >/dev/null; rc=$?
expect "set --confirm that is refused: exits 1" "1" "$rc"
expect "set --confirm that is refused: nothing waits" "" "$(test -f "$pf" && echo 1)"
expect "set --confirm that is refused: no timer was scheduled" "" "$(grep -c 'systemd-run' "$SD_LOG" | sed 's/^0$//')"
cfreset; printf '{"v":1}\n' >"$saved_file"
SD_FAIL=1 cf set DP-1 --scale 1.5 --confirm 10 >/dev/null; rc=$?
expect "set --confirm when the timer cannot be scheduled: exits 1" "1" "$rc"
expect_has "set --confirm when the timer cannot be scheduled: says the change was undone" "so the change was undone" "$(SD_FAIL=1 cf set DP-1 --scale 1.5 --confirm 10)"
expect "set --confirm when the timer cannot be scheduled: nothing is left waiting" "" "$(test -f "$pf" && echo 1)"
expect "set --confirm when the timer cannot be scheduled: the saved monitors are as before" '{"v":1}' "$(jq -c . "$saved_file")"
expect_has "set --confirm when the timer cannot be scheduled: the config was reloaded" "reload" "$(mcalls)"

# a refused timer for a second change must not lose the first change's undo
cfreset; printf '{"v":"confirmed"}\n' >"$saved_file"
cf set DP-1 --scale 1.5 --confirm 10 >/dev/null
printf '{"v":"after first"}\n' >"$saved_file"
SD_FAIL=1 cf set DP-1 --scale 2 --confirm 10 >/dev/null; rc=$?
expect "a second change whose timer cannot be scheduled: exits 1" "1" "$rc"
expect "a second change whose timer cannot be scheduled: goes back to the last confirmed state, not just the first change" '{"v":"confirmed"}' "$(jq -c . "$saved_file")"
expect "a second change whose timer cannot be scheduled: nothing is left waiting" "" "$(test -f "$pf" && echo 1)"

# bad input
cf set DP-1 --scale 1.5 --confirm 0 >/dev/null; expect "--confirm 0 exits 2" "2" "$?"
cf set DP-1 --scale 1.5 --confirm 500 >/dev/null; expect "--confirm 500 exits 2" "2" "$?"
cf set DP-1 --scale 1.5 --confirm soon >/dev/null; expect "--confirm soon exits 2" "2" "$?"
cf set DP-1 --scale 1.5 --confirm >/dev/null; expect "--confirm with no value exits 2" "2" "$?"
cfreset
rm -f "$saved_file"

expect_has "monitor --help explains position and rank" "Position and rank belong to the combination" "$(aos hypr monitor --help)"

# ---- dev is gated ----------------------------------------------------------

# A PATH without any directory that holds a real aos-hypr-dev, so this does
# not depend on whether the machine running the tests has it installed.
without_dev() {
  local IFS=: dir kept=()
  for dir in $PATH; do
    [ -x "$dir/aos-hypr-dev" ] || kept+=("$dir")
  done
  echo "${kept[*]}"
}
out="$(PATH="$(without_dev)" aos hypr dev 2>&1)"; rc=$?
expect "dev is refused where it is not installed" "1" "$rc"
expect_has "dev says how to get it" "tools.dev.users" "$out"

# ---- zsh completions, in a real interactive zsh ----------------------------

if [ -z "${SKIP_COMPLETIONS:-}" ] && command -v zsh >/dev/null 2>&1; then
  # Only the aos package's own directory goes on fpath, as on an installed
  # system: the hypr completion has to be inside it.
  expect "the aos package carries the hypr completion" "yes" "$([ -r "$AOS/share/zsh/site-functions/_aos_hypr" ] && echo yes || echo no)"
  summary="$(zsh modules/hyprland/tests/completion_test.zsh "$AOS" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ]; then
    ok
    echo "completions: $(printf '%s\n' "$summary" | tail -1)"
  else
    bad "zsh completions" "$summary"
  fi
else
  echo "zsh not found: skipping the completion tests"
fi

printf '%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
