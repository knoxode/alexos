# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr sun [show]
aos hypr sun fetch [LATITUDE LONGITUDE] [--force]

Today's sunrise and sunset, which the brightness window follows (06:00 to 22:00,
widened for an earlier sunrise or a later sunset).

  show     what is known now (the default)
  fetch    look the times up and save them. The config runs this itself, in the
           background, when it has nothing for today: Hyprland's Lua gets a few
           milliseconds per callback and a network lookup can take seconds, so
           the lookup must not happen there. The result is a file the config
           only reads: ~/.local/state/hypr/sun.json
           The coordinates default to the ones in the generated host.lua.
           --force ignores the "tried a minute ago" guard and says what went wrong.
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
file="$state/sun.json"
# Tests put fakes in place of these two.
host_lua="${AOS_HYPR_HOST_DATA:-/etc/alexos/hypr}/host.lua"
curl_bin="${AOS_HYPR_CURL:-curl}"

sub="${1:-show}"
case "$sub" in
  -h | --help | help) usage; exit 0 ;;
  show | fetch) if [ $# -gt 0 ]; then shift; fi ;;
  *) echo "aos hypr sun: unknown command '$sub'" >&2; usage >&2; exit 2 ;;
esac

# The saved data, or {} if there is none or it is not an object.
current() {
  if [ -r "$file" ] && jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
    cat "$file"
  else
    echo '{}'
  fi
}

clock() { date -d "@$1" +%H:%M; }

if [ "$sub" = show ]; then
  data="$(current)"
  today="$(date +%F)"
  date_saved="$(jq -r '.date // ""' <<<"$data")"
  tried="$(jq -r '.tried // 0' <<<"$data")"
  if [ "$date_saved" = "$today" ]; then
    echo "sun   sunrise $(clock "$(jq -r .sunrise <<<"$data")"), sunset $(clock "$(jq -r .sunset <<<"$data")") today"
  else
    echo "sun   nothing for today: the brightness window is the default, 06:00 to 22:00"
  fi
  if [ "$tried" -gt 0 ]; then
    when="$(date -d "@$tried" '+%a %H:%M')"
    error="$(jq -r '.error // ""' <<<"$data")"
    if [ -n "$error" ]; then
      echo "      last lookup $when failed: $error"
    elif [ "$date_saved" = "$today" ]; then
      echo "      last lookup $when worked"
    else
      echo "      last lookup $when started, no answer yet"
    fi
  else
    echo "      no lookup has been tried yet"
  fi
  exit 0
fi

# ---- fetch --------------------------------------------------------------------

force=0
args=()
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    *) args+=("$a") ;;
  esac
done

lat="${args[0]:-}"
lon="${args[1]:-}"
if [ -z "$lat" ] || [ -z "$lon" ]; then
  lat="$(sed -n 's/^ *latitude *= *\(-\{0,1\}[0-9.]*\).*/\1/p' "$host_lua" 2>/dev/null | head -n 1 || true)"
  lon="$(sed -n 's/^ *longitude *= *\(-\{0,1\}[0-9.]*\).*/\1/p' "$host_lua" 2>/dev/null | head -n 1 || true)"
fi
if ! [[ "$lat" =~ ^-?[0-9.]+$ ]] || ! [[ "$lon" =~ ^-?[0-9.]+$ ]]; then
  echo "aos hypr sun: no coordinates (give LATITUDE LONGITUDE, or have $host_lua)" >&2
  exit 2
fi

today="$(date +%F)"
now="$(date +%s)"
data="$(current)"

# Two events can start this within moments of each other: the second does nothing.
if [ "$force" = 0 ]; then
  tried="$(jq -r '.tried // 0' <<<"$data")"
  if [ $((now - tried)) -lt 60 ]; then
    exit 0
  fi
fi

save() { # JSON on stdin, replaces the file in one rename
  mkdir -p "$state"
  jq -c . >"$file.tmp.$$" && mv -f "$file.tmp.$$" "$file"
}

# Say we are trying before trying, so a lookup that hangs is not started again.
jq -c --argjson now "$now" '. + {tried: $now} | del(.error)' <<<"$data" | save

url="https://api.sunrise-sunset.org/json?lat=$lat&lng=$lon&date=$today&formatted=0"
# Nothing waits for this, so it can be patient. IPv6 is tried first and, where
# it hangs (it does on some networks), IPv4 second.
body="$("$curl_bin" -fsS --connect-timeout 5 --max-time 10 "$url" 2>/dev/null || "$curl_bin" -4 -fsS --connect-timeout 5 --max-time 10 "$url" 2>/dev/null || true)"

sunrise=""
sunset=""
if [ -n "$body" ] && [ "$(jq -r '.status // ""' <<<"$body" 2>/dev/null || true)" = OK ]; then
  rise_text="$(jq -r '.results.sunrise' <<<"$body")"
  set_text="$(jq -r '.results.sunset' <<<"$body")"
  sunrise="$(date -d "$rise_text" +%s 2>/dev/null || true)"
  sunset="$(date -d "$set_text" +%s 2>/dev/null || true)"
fi

if [[ "$sunrise" =~ ^[0-9]+$ ]] && [[ "$sunset" =~ ^[0-9]+$ ]]; then
  jq -c --arg d "$today" --argjson r "$sunrise" --argjson s "$sunset" --argjson now "$now" \
    '. + {date: $d, sunrise: $r, sunset: $s, tried: $now} | del(.error)' <<<"$data" | save
  if [ "$force" = 1 ]; then echo "sunrise $(clock "$sunrise"), sunset $(clock "$sunset")"; fi
else
  reason="no answer from api.sunrise-sunset.org"
  if [ -n "$body" ]; then reason="the answer was not understood"; fi
  jq -c --arg e "$reason" --argjson now "$now" '. + {tried: $now, error: $e}' <<<"$data" | save
  if [ "$force" = 1 ]; then echo "aos hypr sun: $reason" >&2; fi
  exit 1
fi
