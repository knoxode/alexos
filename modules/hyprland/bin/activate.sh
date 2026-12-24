# shellcheck shell=bash
# Run for each user at a switch and at login (system.userActivationScripts).
#
# 1. Removes the per-file links that Hjem and the old relink left in
#    ~/.config/hypr. They would hide the system config, frozen at an old version.
# 2. Reloads a running Hyprland if its config changed, since swapping the /etc
#    links triggers no file event.

conf="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
state="${XDG_STATE_HOME:-$HOME/.local/state}/hypr"
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr"
system_conf="${AOS_HYPR_SYSTEM_CONF:-/etc/xdg/hypr}"
host_data="${AOS_HYPR_HOST_DATA:-/etc/alexos/hypr}"

reload=(reload)

# Only links, only into the store or an alexos checkout: real files are not ours.
if [ -d "$conf" ] && [ ! -L "$conf" ]; then
  old="$(find "$conf" -type l \( -name '*.lua' -o -name .luarc.json \) \
    \( -lname '/nix/store/*' -o -lname '*/modules/hyprland/lua/*' \) -print -delete)"
  if [ -n "$old" ]; then
    find "$conf" -depth -type d -empty -delete
    rm -rf "${state}-relink"
    # The session has the removed path cached; full-reset looks it up again.
    reload=(reload full-reset)
  fi
fi

now="$(readlink -f "$system_conf" "$host_data/host.lua" "$host_data/devices.lua" || true)"
stamp="$state/deployed"
if [ "${#reload[@]}" -eq 1 ] && [ "$now" = "$(cat "$stamp" 2>/dev/null || true)" ]; then
  exit 0
fi

for socket in "$runtime"/*/.socket.sock; do
  [ -S "$socket" ] || continue
  timeout 5 hyprctl -i "$(basename "$(dirname "$socket")")" "${reload[@]}" >/dev/null ||
    echo "Hyprland did not reload its config: run hyprctl ${reload[*]}" >&2
done

mkdir -p "$state"
printf '%s\n' "$now" >"$stamp"
