#!/usr/bin/env bash
# aos hypr dev relink: run the Hyprland config from a checkout, live.
#
#   aos hypr dev relink on [LUA_DIR]   make ~/.config/hypr a link to the checkout's Lua
#   aos hypr dev relink off            remove the link: back to the system's config
#   aos hypr dev relink status
#
# Hyprland prefers ~/.config/hypr to the system's /etc/xdg/hypr, so one link is
# the whole switch. It lasts through rebuilds and reboots until `off`. Hyprland
# watches the files behind it: saving one reloads the config.
#
# A real ~/.config/hypr is never replaced unless it is empty.

set -euo pipefail

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
DEFAULT_SRC="${HYPR_LUA_SRC:-$HOME/alexos/modules/hyprland/lua}"

# A plain reload keeps the path it found at start; full-reset looks it up again.
reload() {
  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1; then
    timeout 5 hyprctl reload full-reset >/dev/null || echo "Hyprland did not reload: run hyprctl reload full-reset" >&2
  fi
}

case "${1:-status}" in
  on)
    src="$(realpath -e -- "${2:-$DEFAULT_SRC}")" || exit 1
    [ -e "$src/hyprland.lua" ] || { echo "no hyprland.lua in $src" >&2; exit 1; }
    if [ -d "$CONF" ] && [ ! -L "$CONF" ]; then
      rmdir "$CONF" 2>/dev/null || {
        echo "refusing: $CONF is a real directory with files in it. Move them away first:" >&2
        ls -A "$CONF" >&2
        exit 1
      }
    elif [ -e "$CONF" ] && [ ! -L "$CONF" ]; then
      echo "refusing: $CONF is a file" >&2
      exit 1
    fi
    mkdir -p "$(dirname "$CONF")"
    ln -sfnT "$src" "$CONF"
    echo "live from $src"
    reload
    ;;

  off)
    if [ -L "$CONF" ]; then
      rm "$CONF"
      echo "back to the system config"
      reload
    else
      echo "nothing to undo (not relinked)"
    fi
    ;;

  status)
    if [ -L "$CONF" ]; then
      echo "RELINKED to $(readlink "$CONF")"
    else
      echo "not relinked"
    fi
    ;;

  *) echo "usage: $0 on [dir] | off | status" >&2; exit 2 ;;
esac
