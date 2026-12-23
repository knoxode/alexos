#!/usr/bin/env bash
#
# Apply the AC/battery Wi-Fi powersave policy.
#
# NetworkManager re-applies wifi.powersave on every association, so its
# dispatcher runs this after `up`. udev runs it when the AC adapter changes.
# Desktops have no Mains supply; treat them as always on AC (powersave off).
set -euo pipefail

# The sysfs roots are overridable so the self-test can use a fake tree.
power_supply_dir=${WIFI_POWERSAVE_POWER_SUPPLY_DIR:-/sys/class/power_supply}
net_dir=${WIFI_POWERSAVE_NET_DIR:-/sys/class/net}

ac_online=1
for supply in "$power_supply_dir"/*; do
  [ -r "$supply/type" ] || continue
  [ "$(<"$supply/type")" = "Mains" ] || continue
  [ -r "$supply/online" ] || continue
  ac_online=$(<"$supply/online")
  break
done

if [ "$ac_online" = 1 ]; then
  target=off
else
  target=on
fi

for iface in "$net_dir"/*; do
  [ -d "$iface/wireless" ] || continue
  # The interface can be down or disappearing; the next event re-applies it.
  iw dev "${iface##*/}" set power_save "$target" 2>/dev/null || true
done
