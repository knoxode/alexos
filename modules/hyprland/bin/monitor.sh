# shellcheck shell=bash
usage() {
  cat <<'EOF'
aos hypr monitor <command>

Where each monitor sits, how sharp it is, and which workspaces it owns. What
you save is kept in ~/.local/state/hypr/monitors.json and used whenever those
monitors are connected. With nothing saved the config places monitors as it
always did.

  list [--color WHEN | --json]       what is connected, and what is saved for it
  set NAME [OPTION...]               save something about a monitor, and apply it
  save                               save the layout as it is now
  reset setup|NAME                   forget the saved setup, or one monitor's mode and scale
  keep                               confirm a change made with --confirm
  revert                             undo a change made with --confirm, now
  pending [--json]                   is a change waiting to be confirmed?

set takes the monitor's port (eDP-1, DP-1: see `list`) and, as flags or as
key=value words:

  --position P   right-of:NAME  left-of:NAME  above:NAME  below:NAME  X,Y  auto
  --mode M       2560x1440@60 (a mode the monitor lists), or auto
  --scale S      1  1.25  1.5  2 ... , or auto
  --rank N       which workspaces it owns: rank 1 first (this combination of monitors)
  --replace      if the position is taken: take it, the other monitor goes to the far right
  --insert       if the position is taken: take it, the other monitor moves beside it
  --confirm N    undo the change after N seconds (1 to 120) unless `keep` is run:
                 for changes that could leave a screen unusable. The undo is a
                 systemd timer, so it happens even if the terminal or panel is gone.

Position and rank belong to the combination of monitors connected together (a
"setup"); mode and scale belong to the monitor, wherever it is plugged in.
If the position you ask for is taken, set shows the conflict and, in a
terminal, asks what to do; elsewhere it fails and names --replace and --insert.

Examples:
  aos hypr monitor list
  aos hypr monitor set DP-1 --position right-of:eDP-1
  aos hypr monitor set DP-1 --scale 1.25 --mode 2560x1440@144
  aos hypr monitor save
  aos hypr monitor reset setup
EOF
}

state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"

die() {
  echo "aos hypr monitor: $1" >&2
  exit "${2:-2}"
}

# The message of a failed call, without the layers of "aos hypr ipc: ipc: monitors.set:".
clean() {
  local text="$1"
  text="${text#aos hypr ipc: }"
  text="${text#ipc: }"
  text="${text#monitors.set: }"
  text="${text#monitors.save: }"
  text="${text#monitors.reset: }"
  printf '%s' "$text"
}

pending_file="$state/monitor-pending.json"

# Find the running Hyprland, as a timer (which has no session environment) must.
ensure_hypr() {
  if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    HYPRLAND_INSTANCE_SIGNATURE="$(find "/run/user/$(id -u)/hypr" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null | sort -rn | sed -n 1p | cut -d' ' -f2)"
    export HYPRLAND_INSTANCE_SIGNATURE
  fi
  [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] || die "no running Hyprland session found" 1
}

# Replace a file in one rename, so a reader never sees half of it.
write_atomic() { # path, text on stdin
  mkdir -p "$(dirname "$1")"
  cat >"$1.tmp.$$" && mv -f "$1.tmp.$$" "$1"
}

# Stop the undo timer of the change waiting now (not its service: when the timer
# has fired, that service is the undo itself, running).
stop_timer() { # unit name
  [ -n "${1:-}" ] || return 0
  systemctl --user stop "$1.timer" >/dev/null 2>&1 || true
}

# The unit of the change waiting now, or nothing.
pending_unit() {
  if [ -r "$pending_file" ]; then
    jq -r '.unit // empty' "$pending_file" 2>/dev/null || true
  fi
}

# What the saved monitors were before this change, as a JSON value: the file's
# text, or null when there was no file. When a change is already waiting for
# confirmation, what it started from: undoing goes back to the last confirmed state.
previous_state() {
  if [ -r "$pending_file" ] && jq -e '.previous' "$pending_file" >/dev/null 2>&1; then
    jq -c '.previous' "$pending_file"
  elif [ -f "$state/monitors.json" ]; then
    jq -Rs . <"$state/monitors.json"
  else
    echo null
  fi
}

# Put the saved monitors back as they were before the change that is waiting,
# forget it, and reload the config so what is live follows.
undo_now() {
  local unit
  unit="$(pending_unit)"
  if jq -e '.previous == null' "$pending_file" >/dev/null; then
    rm -f "$state/monitors.json"
  else
    jq -r '.previous' "$pending_file" | write_atomic "$state/monitors.json"
  fi
  rm -f "$pending_file"
  stop_timer "$unit"
  ensure_hypr
  # The config reads the saved monitors when it loads, which also drops what
  # the running config remembers; it applies each monitor once.
  hyprctl reload >/dev/null
}

# A change was applied and has to be confirmed within $2 seconds, or it is undone.
#
# Each change gets its own unit name. A fixed name collides when the next change
# comes while the last undo's service still exists ("Unit ... was already loaded").
# AccuracySec matters too: systemd may fire a timer up to a minute late by default
# (to batch wake-ups), so a "10 second" undo took 16 to 30. One second is exact enough.
arm_revert() { # previous (JSON value), seconds, summary
  local now deadline id unit old_unit
  now="$(date +%s)"
  deadline=$((now + $2))
  id="$now-$$"
  unit="aos-hypr-monitor-revert-$id"
  old_unit="$(pending_unit)"

  jq -nc --arg id "$id" --arg unit "$unit" --argjson deadline "$deadline" --argjson prev "$1" --arg summary "$3" \
    '{id: $id, unit: $unit, deadline: $deadline, previous: $prev, summary: $summary}' | write_atomic "$pending_file"

  if systemd-run --user --quiet --collect --unit="$unit" --on-active="${2}s" \
    --timer-property=AccuracySec=1s \
    "$(command -v aos)" hypr monitor revert --id "$id" >/dev/null 2>&1; then
    stop_timer "$old_unit" # the earlier change's timer is stale now
    return 0
  fi

  # No timer means no undo. A change that cannot be undone is not left applied.
  stop_timer "$old_unit"
  undo_now
  die "could not schedule the undo (systemd-run failed), so the change was undone" 1
}

# Call an entry point; on failure print why and return its status.
call() {
  local out
  if out="$(aos-hypr-ipc call "$@" 2>&1)"; then
    return 0
  fi
  clean "$out" >&2
  echo >&2
  return 1
}

cmd="${1:-}"

case "$cmd" in
  "" | -h | --help | help)
    usage
    ;;

  set)
    shift
    name="${1:-}"
    case "$name" in
      "" | -*) die "set needs a monitor (see: aos hypr monitor list)" ;;
    esac
    shift

    words=()
    resolved=false
    confirm=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --position | --mode | --scale | --rank)
          [ $# -ge 2 ] || die "$1 needs a value"
          words+=("${1#--}=$2")
          shift
          ;;
        --resolve)
          [ $# -ge 2 ] || die "--resolve needs replace or insert"
          words+=("resolve=$2")
          resolved=true
          shift
          ;;
        --confirm)
          [ $# -ge 2 ] || die "--confirm needs a number of seconds"
          [[ "$2" =~ ^[0-9]+$ ]] && [ "$2" -ge 1 ] && [ "$2" -le 120 ] || die "--confirm takes 1 to 120 seconds"
          confirm="$2"
          shift
          ;;
        --replace) words+=("resolve=replace"); resolved=true ;;
        --insert) words+=("resolve=insert"); resolved=true ;;
        -h | --help) usage; exit 0 ;;
        *=*) words+=("$1") ;;
        *) die "unknown option '$1' (see: aos hypr monitor --help)" ;;
      esac
      shift
    done

    previous="$(previous_state)"
    arm() {
      if [ -n "$confirm" ]; then
        arm_revert "$previous" "$confirm" "$name ${words[*]}"
        echo "waiting for confirmation: undone in $confirm s unless you run: aos hypr monitor keep"
      fi
    }

    # A conflict comes back as an error that starts "conflict:". At a terminal
    # it can be settled there; anywhere else the options are in the message.
    if out="$(aos-hypr-ipc call monitors.set "$name" "${words[@]}" 2>&1)"; then
      echo "saved: $name ${words[*]}"
      arm
      exit 0
    fi
    msg="$(clean "$out")"

    if [[ "$msg" == conflict:* ]] && ! $resolved && [ -t 0 ] && [ -t 1 ]; then
      printf '%s\n\n' "$msg"
      printf 'Replace, insert, or cancel? [r/i/c] '
      read -r answer || answer=c
      case "$answer" in
        r | R | replace) pick=replace ;;
        i | I | insert) pick=insert ;;
        *) echo "nothing changed."; exit 1 ;;
      esac
      if [ "$pick" = insert ] && [[ "$msg" != *"resolve=insert"* ]]; then
        die "insert is not possible here (the other monitor is not in the same place relative to the same monitor)" 1
      fi
      if call monitors.set "$name" "${words[@]}" "resolve=$pick"; then
        echo "saved: $name ${words[*]} (resolve=$pick)"
        arm
        exit 0
      fi
      exit 1
    fi

    printf '%s\n' "$msg" >&2
    exit 1
    ;;

  save)
    shift
    call monitors.save || exit 1
    echo "saved the layout as it is now"
    ;;

  reset)
    shift
    what="${1:-}"
    [ -n "$what" ] || die "reset needs 'setup' or a monitor name"
    call monitors.reset "$what" || exit 1
    echo "forgot: $what"
    ;;

  keep)
    [ -r "$pending_file" ] || die "nothing is waiting for confirmation" 1
    stop_timer "$(pending_unit)"
    rm -f "$pending_file"
    echo "kept"
    ;;

  revert)
    shift
    want=""
    if [ "${1:-}" = "--id" ]; then
      want="${2:?--id needs a value}"
    fi
    if [ ! -r "$pending_file" ]; then
      # A timer that fires after `keep` found nothing to undo: that is fine.
      [ -n "$want" ] && exit 0
      die "nothing is waiting for confirmation" 1
    fi
    if [ -n "$want" ] && [ "$(jq -r '.id' "$pending_file")" != "$want" ]; then
      exit 0 # an old timer: a newer change has taken over
    fi
    undo_now
    echo "undone: the monitors are as they were"
    ;;

  pending)
    shift
    as_json=false
    if [ "${1:-}" = "--json" ]; then as_json=true; fi
    if [ ! -r "$pending_file" ]; then
      if $as_json; then echo '{}'; exit 0; fi
      echo "nothing is waiting for confirmation"
      exit 1
    fi
    now="$(date +%s)"
    out="$(jq -c --argjson now "$now" '{id, summary, deadline, seconds_left: ([.deadline - $now, 0] | max)}' "$pending_file")"
    if $as_json; then
      printf '%s\n' "$out"
    else
      jq -r '"waiting for confirmation: \(.summary), undone in \(.seconds_left) s unless you run: aos hypr monitor keep"' <<<"$out"
    fi
    ;;

  list)
    shift
    color=auto
    as_json=false
    while [ $# -gt 0 ]; do
      case "$1" in
        --color)
          [ $# -ge 2 ] || die "--color needs auto, always or never"
          color="$2"
          shift
          ;;
        --json) as_json=true ;;
        *) die "list: unknown option '$1' (see: aos hypr monitor --help)" ;;
      esac
      shift
    done
    colour=false
    case "$color" in
      always) colour=true ;;
      never) colour=false ;;
      auto) if [ -z "${NO_COLOR:-}" ] && [ -t 1 ]; then colour=true; fi ;;
      *) die "--color takes auto, always or never" ;;
    esac

    command -v hyprctl >/dev/null 2>&1 || die "hyprctl not found: is Hyprland installed for this user?" 1
    if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
      HYPRLAND_INSTANCE_SIGNATURE="$(find "/run/user/$(id -u)/hypr" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null | sort -rn | sed -n 1p | cut -d' ' -f2)"
      export HYPRLAND_INSTANCE_SIGNATURE
    fi
    [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] || die "no running Hyprland session found" 1

    live="$(timeout 3 hyprctl monitors -j 2>/dev/null)" || die "Hyprland did not answer" 1
    saved='{}'
    if [ -r "$state/monitors.json" ]; then
      saved="$(cat "$state/monitors.json")"
    fi
    # The refresh rate ceilings the config holds now (on battery), by port.
    limits='{}'
    if [ -r "$state/monitor-limits.json" ]; then
      limits="$(cat "$state/monitor-limits.json")"
    fi

    # One jq program works out what is connected and what is saved for it, as
    # JSON (this is what --json prints, for tools such as the Noctalia panel).
    # The text view below is drawn from that same JSON.
    # shellcheck disable=SC2016  # jq program, not shell
    info="$(printf '%s' "$live" | jq -c --argjson db "$saved" --argjson limits "$limits" '
      def pos_text($names): if . == null then null
        else ((capture("^(?<side>right-of|left-of|above|below):(?<ref>.*)$")? // null) as $m
              | if $m then $m.side + ":" + ($names[$m.ref] // $m.ref) else . end) end;
      def key: if (.description // "") == "" then "port:" + .name else .description end;
      # The config writes an empty table as [] (it cannot tell it from an empty
      # list), so what should be an object may arrive as an array.
      def obj: if type == "object" then . else {} end;
      . as $mons
      | ($mons | map(key)) as $descs
      | ($mons | map({key: key, value: .name}) | from_entries) as $names
      | ($db.setups // []) as $setups
      | ($setups | map(select((.members | sort) == ($descs | sort)))) as $exact
      | ($setups | map(select(.members | all(. as $m | $descs | any(. == $m)))) | sort_by(-(.members | length))) as $subs
      | (if ($exact | length) > 0 then {how: "exact", setup: $exact[0]}
         elif ($subs | length) > 0 then {how: "base", setup: $subs[0]}
         else {how: "none"} end) as $pick
      | {
          setup: {how: $pick.how, have: ($pick.setup.members // [] | length), total: ($descs | length)},
          monitors: [ $mons[] as $m
            | ($m | key) as $id
            | (($db.monitors | obj)[$id] // {}) as $device
            | ((($pick.setup.layout // {}) | obj)[$id] // {}) as $place
            | {
                name: $m.name,
                key: $id,
                description: ($m.description // ""),
                width: $m.width, height: $m.height,
                refresh: ($m.refreshRate * 100 | round / 100),
                scale: ($m.scale * 100 | round / 100),
                x: $m.x, y: $m.y,
                focused: ($m.focused // false),
                modes: ($m.availableModes // []),
                refresh_limit: ($limits | obj)[$m.name],
                saved: {
                  mode: $device.mode, scale: $device.scale,
                  position: ($place.position | pos_text($names)),
                  rank: $place.rank
                } | with_entries(select(.value != null))
              } ]
        }
    ')" || die "could not read the monitors" 1

    if $as_json; then
      printf '%s\n' "$info"
      exit 0
    fi

    # shellcheck disable=SC2016  # jq program, not shell
    printf '%s' "$info" | jq -r '
      .setup as $s
      | (.monitors[]
         | . as $m
         | [ ($m.saved | if .mode then "mode=" + .mode else empty end),
             ($m.saved | if .scale then "scale=" + (.scale | tostring) else empty end),
             ($m.saved | if .position then "position=" + .position else empty end),
             ($m.saved | if .rank then "rank=" + (.rank | tostring) else empty end) ] as $bits
         | ["M", $m.name,
            "\($m.width)x\($m.height)@\($m.refresh)",
            "scale \($m.scale)",
            "at \($m.x),\($m.y)",
            $m.description,
            ($bits | join(" "))] | @tsv),
        (["S", $s.how, ($s.have | tostring), ($s.total | tostring)] | @tsv)
    ' | awk -F'\t' -v colour="$colour" '
      function paint(code, s) { return colour == "true" ? "\033[" code "m" s "\033[0m" : s }
      $1 == "M" { n++; name[n] = $2; mode[n] = $3; scale[n] = $4; at[n] = $5; desc[n] = $6; saved[n] = $7
                  if (length($2) > w1) w1 = length($2); if (length($3) > w2) w2 = length($3)
                  if (length($4) > w3) w3 = length($4); if (length($5) > w4) w4 = length($5) }
      $1 == "S" { how = $2; have = $3; total = $4 }
      END {
        for (i = 1; i <= n; i++) {
          printf "  %s  %s  %s  %s  %s\n", paint("1", sprintf("%-" w1 "s", name[i])), sprintf("%-" w2 "s", mode[i]),
            sprintf("%-" w3 "s", scale[i]), sprintf("%-" w4 "s", at[i]), paint("2", desc[i])
          if (saved[i] != "") printf "  %s  %s\n", sprintf("%-" w1 "s", ""), paint("36", "saved: " saved[i])
        }
        if (how == "exact") text = paint("32", "saved for exactly these monitors")
        else if (how == "base") text = paint("33", "no setup for exactly these monitors: using the one for " have " of " total ", the rest go to the right")
        else text = paint("2", "nothing saved for these monitors: placed automatically")
        printf "\n  setup  %s\n", text
      }
    '
    ;;

  *)
    die "unknown command '$cmd' (see: aos hypr monitor --help)"
    ;;
esac
