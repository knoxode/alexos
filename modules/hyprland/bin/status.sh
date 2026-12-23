# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr status [--color WHEN]

One screen answering "what state is the Hyprland config in right now?".
Read-only: it changes nothing, so it is safe to run at any time.

  ok     as expected
  info   something to know, not a problem
  warn   works, but probably not what you meant (a leftover dry run, links
         from two places, errors in the log)
  FAIL   broken (no session, config errors, broken links, config not loaded)

Exits 1 if anything is FAIL, otherwise 0. WHEN is auto, always or never.

Checked: the session answers, the config loaded without errors, the files in
~/.config/hypr are linked from one place, the debug rules, the log and its
prune timer, the power source and profile, the last brightness, the monitors.
EOF
}

color=auto
while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help | help) usage; exit 0 ;;
    --color) color="${2:?--color needs auto, always or never}"; shift ;;
    *) echo "aos hypr status: unknown option '$1'" >&2; exit 2 ;;
  esac
  shift
done

colour=false
case "$color" in
  always) colour=true ;;
  never) colour=false ;;
  auto) if [ -z "${NO_COLOR:-}" ] && [ -t 1 ]; then colour=true; fi ;;
  *) echo "aos hypr status: --color takes auto, always or never" >&2; exit 2 ;;
esac

# Where things live. The environment variables are what the tests redirect.
state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
conf="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
relink_state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-relink"
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr"
power_supply="${AOS_HYPR_POWER_SUPPLY:-/sys/class/power_supply}"

problems=0
warnings=0
esc=$'\033'

paint() { # CODE TEXT
  if $colour; then printf '%s[%sm%s%s[0m' "$esc" "$1" "$2" "$esc"; else printf '%s' "$2"; fi
}

# row LABEL LEVEL TEXT...  (a second line of the same row: row "" "" TEXT)
row() {
  local label="$1" level="$2"
  shift 2
  local shown=""
  case "$level" in
    ok) shown="$(paint 32 'ok  ')" ;;
    info) shown="$(paint 2 'info')" ;;
    warn) shown="$(paint 33 'warn')"; warnings=$((warnings + 1)) ;;
    FAIL) shown="$(paint '1;31' 'FAIL')"; problems=$((problems + 1)) ;;
    *) shown="    " ;;
  esac
  printf '  %s %s  %s\n' "$(paint 1 "$(printf '%-10s' "$label")")" "$shown" "$*"
}

clock() { date -d "@$1" +%H:%M; }

# ---- session ---------------------------------------------------------------

running=false
sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
if [ -z "$sig" ]; then
  # Outside the session (an ssh shell, say): the newest instance is the running one.
  sig="$(find "$runtime" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null | sort -rn | sed -n 1p | cut -d' ' -f2 || true)"
fi

if ! command -v hyprctl >/dev/null 2>&1; then
  row session FAIL "hyprctl not found: is Hyprland installed for this user?"
elif [ -z "$sig" ]; then
  row session FAIL "no running Hyprland session found"
else
  export HYPRLAND_INSTANCE_SIGNATURE="$sig"
  # A frozen compositor is the case worth catching: ask with a time limit.
  version="$(timeout 3 hyprctl version -j 2>/dev/null | jq -r '.version // empty' 2>/dev/null || true)"
  if [ -n "$version" ]; then
    running=true
    row session ok "Hyprland $version, answering"
  else
    row session FAIL "Hyprland does not answer (hyprctl version timed out after 3 s): frozen?"
  fi
fi

# ---- config ----------------------------------------------------------------

if $running; then
  errors="$(timeout 3 hyprctl configerrors 2>/dev/null || true)"
  errors="$(printf '%s\n' "$errors" | sed '/^[[:space:]]*$/d')"
  if [ -z "$errors" ]; then
    row config ok "no config errors"
  else
    count="$(printf '%s\n' "$errors" | wc -l)"
    row config FAIL "$(printf '%s\n' "$errors" | sed -n 1p | cut -c1-150)"
    if [ "$count" -gt 1 ]; then row "" "" "($((count - 1)) more: hyprctl configerrors)"; fi
  fi
fi

# The config publishes its entry points when it loads, so the registry's age is
# when it last loaded. Older than the session means this session never loaded it.
registry="$state/ipc.json"
if [ -r "$registry" ]; then
  loaded="$(stat -c %Y "$registry")"
  entries="$(jq 'length' "$registry" 2>/dev/null || echo '?')"
  started=0
  if $running && [ -e "$runtime/$sig" ]; then
    started="$(stat -c %W "$runtime/$sig" 2>/dev/null || echo 0)"
    if [ "$started" = 0 ] || [ "$started" = "-" ]; then started="$(stat -c %Y "$runtime/$sig")"; fi
  fi
  if [ "$started" -gt 0 ] && [ "$loaded" -lt "$started" ]; then
    row loaded FAIL "last published at $(clock "$loaded"), before this session started at $(clock "$started"): the config has not loaded"
  else
    row loaded ok "last loaded at $(clock "$loaded"), $entries entry points"
  fi
else
  row loaded FAIL "no registry at $registry: has Hyprland loaded this config?"
fi

# ---- links -----------------------------------------------------------------

if [ -d "$conf" ]; then
  total=0
  from_store=0
  from_elsewhere=0
  broken=0
  list=()
  # Generated files stay store links even while the rest is relinked.
  while IFS=$'\t' read -r rel target; do
    total=$((total + 1))
    if [ ! -e "$conf/$rel" ]; then
      broken=$((broken + 1))
      list+=("$rel")
    fi
    case "$rel" in
      host.lua | devices.lua | .luarc.json) continue ;;
    esac
    case "$target" in
      /nix/store/*) from_store=$((from_store + 1)) ;;
      *) from_elsewhere=$((from_elsewhere + 1)) ;;
    esac
  done < <(find "$conf" -type l -printf '%P\t%l\n' | sort)

  plain="$(find "$conf" -type f -name '*.lua' | wc -l)"
  relinked=false
  [ -e "$relink_state/state.tsv" ] && relinked=true

  if [ "$broken" -gt 0 ]; then
    row links FAIL "$broken broken link(s): ${list[*]:0:3}$([ "$broken" -gt 3 ] && echo ' ...')"
  elif $relinked && [ "$from_elsewhere" -eq 0 ] && [ "$from_store" -gt 0 ]; then
    row links warn "relink is on, but nothing points at the checkout any more: a switch or boot relinked it. aos hypr dev relink off is safe (it only drops the state)"
  elif $relinked && [ "$from_store" -gt 0 ]; then
    row links warn "relink is on, but $from_store file(s) went back to the store ($from_elsewhere still at the checkout): aos hypr dev relink off, then on"
  elif $relinked; then
    row links info "relinked by aos hypr dev: $from_elsewhere file(s) from the checkout"
  elif [ "$from_elsewhere" -gt 0 ]; then
    row links warn "$from_elsewhere link(s) point outside the store with no relink state: a hand link?"
  else
    row links ok "$total file(s) linked, all from the store"
  fi
  if [ "$plain" -gt 0 ]; then
    row "" warn "$plain .lua file(s) in $conf are real files, not links: not managed"
  fi
else
  row links FAIL "$conf does not exist"
fi

# ---- debug rules -----------------------------------------------------------

debug_file="$state/debug"
if [ -r "$debug_file" ]; then
  rules="$(sed '/^[[:space:]]*\(#.*\)\?$/d' "$debug_file")"
else
  rules=""
fi
if [ -z "$rules" ]; then
  row debug ok "no debug rules: default logging"
else
  count="$(printf '%s\n' "$rules" | wc -l)"
  if printf '%s\n' "$rules" | grep -Eq '(^|[[:space:]])dryrun([[:space:]]|$)|skip='; then
    row debug warn "$count rule(s), and some dry-run or skip: planned changes are not being applied (aos hypr debug list)"
  else
    row debug info "$count rule(s) set: more logging than the default (aos hypr debug list)"
  fi
fi

# ---- log -------------------------------------------------------------------

log="$state/alexos.jsonl"
if [ -r "$log" ]; then
  size="$(du -h "$log" | cut -f1)"
  archives="$(find "$state" -maxdepth 1 -name 'alexos-*.jsonl' | wc -l)"
  last="$(tail -n 50 "$log" | jq -R -r 'fromjson? | .ts' 2>/dev/null | sed '/^$/d' | tail -n 1 || true)"
  last_time="${last#*T}"
  # Unseen errors and warnings: newer than the marker `aos hypr logs --since-last`
  # leaves; the last hour when no one has looked yet. Reading, never moving it.
  mark="$(cat "$state/logs-seen" 2>/dev/null || true)"
  if [[ "$mark" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}$ ]]; then
    since="$mark"
    window="not seen yet"
    quiet="no unseen errors or warnings"
    hint="aos hypr logs --since-last -l warn"
  else
    since="$(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S)"
    window="in the last hour"
    quiet="no errors or warnings in the last hour"
    hint="aos hypr logs --since-last -l warn"
  fi
  errs="$(jq -R -r --arg s "$since" 'fromjson? | select(.ts > $s and .level == "error") | 1' "$log" 2>/dev/null | wc -l || true)"
  warns="$(jq -R -r --arg s "$since" 'fromjson? | select(.ts > $s and .level == "warn") | 1' "$log" 2>/dev/null | wc -l || true)"
  text="$size today, $archives archive(s); last record ${last_time:-none}"
  if [ "$errs" -gt 0 ] || [ "$warns" -gt 0 ]; then
    row log warn "$text; $errs error(s), $warns warning(s) $window ($hint)"
  else
    row log ok "$text; $quiet"
  fi
else
  row log info "no log yet at $log"
fi

# ---- prune timer -----------------------------------------------------------

if command -v systemctl >/dev/null 2>&1; then
  active="$(systemctl --user show hypr-log-prune.timer -p ActiveState --value 2>/dev/null || true)"
  if [ "$active" = active ]; then
    next="$(systemctl --user show hypr-log-prune.timer -p NextElapseUSecRealtime --value 2>/dev/null || true)"
    row pruning ok "daily timer active, next run ${next:-unknown}"
  elif [ -n "$active" ]; then
    row pruning warn "the log prune timer is $active: old logs will not be removed"
  else
    row pruning info "no log prune timer found for this user"
  fi
fi

# ---- power and brightness --------------------------------------------------

on_ac="unknown"
battery=""
for supply in "$power_supply"/*; do
  [ -d "$supply" ] || continue
  kind="$(cat "$supply/type" 2>/dev/null || true)"
  case "$kind" in
    Mains) if [ "$(cat "$supply/online" 2>/dev/null || echo 0)" = 1 ]; then on_ac=yes; elif [ "$on_ac" != yes ]; then on_ac=no; fi ;;
    Battery) battery="$(cat "$supply/capacity" 2>/dev/null || true)" ;;
  esac
done
profile="$(timeout 2 powerprofilesctl get 2>/dev/null || true)"
case "$on_ac" in
  yes) source_text="on AC" ;;
  no) source_text="on battery" ;;
  *) source_text="power source unknown" ;;
esac
row power info "$source_text${battery:+, battery $battery%}, profile ${profile:-unknown}"

if [ -r "$log" ]; then
  # The config logs one `brightness` record per update: the last one is what it last worked out.
  record="$(jq -R -c 'fromjson? | select(.msg == "brightness")' "$log" 2>/dev/null | tail -n 1 || true)"
  if [ -n "$record" ]; then
    percent="$(printf '%s' "$record" | jq -r '.data.percent // "?"')"
    at="$(printf '%s' "$record" | jq -r '.ts' | cut -c12-16)"
    row brightness info "last set to $percent% at $at"
  else
    row brightness info "no brightness update in the log yet"
  fi
fi

# ---- sun -------------------------------------------------------------------
# The brightness window follows today's sunrise and sunset, looked up in the
# background and kept in sun.json (aos hypr sun).

sun_file="$state/sun.json"
sun_today="$(date +%F)"
sun_date=""
sun_tried=0
sun_error=""
if [ -r "$sun_file" ]; then
  sun_date="$(jq -r '.date // ""' "$sun_file" 2>/dev/null || true)"
  sun_tried="$(jq -r '.tried // 0' "$sun_file" 2>/dev/null || echo 0)"
  sun_error="$(jq -r '.error // ""' "$sun_file" 2>/dev/null || true)"
fi
if [ "$sun_date" = "$sun_today" ]; then
  row sun ok "sunrise $(date -d "@$(jq -r .sunrise "$sun_file")" +%H:%M), sunset $(date -d "@$(jq -r .sunset "$sun_file")" +%H:%M) (aos hypr sun)"
elif [ -n "$sun_error" ]; then
  row sun warn "the lookup failed at $(date -d "@$sun_tried" +%H:%M) ($sun_error): the brightness window is the default 06:00-22:00 (aos hypr sun fetch --force)"
else
  row sun info "no sun times for today yet: the default 06:00-22:00 window applies until the background lookup answers (aos hypr sun)"
fi

# ---- a monitor change waiting to be confirmed ------------------------------------
# A change made with `aos hypr monitor set --confirm` is undone by a timer unless
# it is kept. If it is still here, someone is looking at a screen deciding.

mon_pending="$state/monitor-pending.json"
if [ -r "$mon_pending" ]; then
  left="$(jq -r --argjson now "$(date +%s)" '[.deadline - $now, 0] | max' "$mon_pending" 2>/dev/null || echo 0)"
  what="$(jq -r '.summary // "a change"' "$mon_pending" 2>/dev/null || echo "a change")"
  row confirm warn "a monitor change is waiting to be confirmed (${what}), undone in ${left} s unless kept (aos hypr monitor keep)"
fi

# ---- automation switches ---------------------------------------------------

# automation.json says which systems are paused (see lib/automation.lua). A
# pause whose time has passed while Hyprland was not running is not one.
auto_file="$state/automation.json"
if [ -r "$auto_file" ]; then
  if now="$(date +%s)" && paused="$(jq -r --argjson now "$now" '
        [ to_entries[]
          | select(.value.paused == true and (.value.until == null or .value.until > $now))
          | .key + (if .value.until then " until " + (.value.until | strflocaltime("%H:%M")) else " until resumed" end) ]
        | join(", ")' "$auto_file" 2>/dev/null)"; then
    if [ -z "$paused" ]; then
      row automation ok "brightness and power profiles follow the automation"
    elif [[ "$paused" == *"until resumed"* ]]; then
      row automation warn "paused: $paused (aos hypr ipc call automation.resume all)"
    else
      row automation info "paused: $paused"
    fi
  else
    row automation warn "$auto_file is not valid JSON: the config ignores it"
  fi
else
  row automation ok "brightness and power profiles follow the automation"
fi

# ---- monitors --------------------------------------------------------------

if $running; then
  monitors="$(timeout 3 hyprctl monitors -j 2>/dev/null | jq -r '.[] | "\(.name)  \(.width)x\(.height)@\(.refreshRate * 100 | round / 100)  scale \(.scale * 100 | round / 100)  at \(.x),\(.y)"' 2>/dev/null || true)"
  if [ -z "$monitors" ]; then
    row monitors FAIL "Hyprland reports no monitors"
  else
    first=true
    while IFS= read -r line; do
      if $first; then row monitors ok "$line"; first=false; else row "" "" "$line"; fi
    done <<<"$monitors"
  fi
fi

# ---- verdict ---------------------------------------------------------------

echo
if [ "$problems" -gt 0 ]; then
  echo "  $(paint '1;31' "$problems problem(s)"), $warnings warning(s)"
  exit 1
elif [ "$warnings" -gt 0 ]; then
  echo "  $(paint 33 "$warnings warning(s)"), no problems"
else
  echo "  $(paint 32 'all fine')"
fi
