#!/usr/bin/env bash
# NetworkManager dispatcher for the "Oxford VPN" profile.
#
# WireGuard's own (fwmark-ed) UDP packets must keep leaving through the
# physical uplink while the University tunnel is up, otherwise a full-tunnel
# default route would carry wg0 inside the VPN (or blackhole it). Keep a copy
# of the physical default routes in a private table and send marked packets
# there. Inner traffic to the homelab is unaffected: its routes on wg0 are
# more specific than any default route.
table=51822
pref=100

sync_routes() {
  for fam in -4 -6; do
    ip "$fam" route flush table "$table" 2>/dev/null || true
    ip "$fam" route show default | while read -r line; do
      case " $line " in
        *" dev tun"* | *" dev wg0 "*) continue ;;
      esac
      # shellcheck disable=SC2086
      ip "$fam" route replace $line table "$table" 2>/dev/null || true
    done
    ip "$fam" rule del pref "$pref" 2>/dev/null || true
    ip "$fam" rule add pref "$pref" fwmark "$WG_FW_MARK" lookup "$table"
  done
}

clear_routes() {
  for fam in -4 -6; do
    ip "$fam" rule del pref "$pref" 2>/dev/null || true
    ip "$fam" route flush table "$table" 2>/dev/null || true
  done
}

case "$2" in
  vpn-up)
    sync_routes
    ;;
  vpn-down)
    clear_routes
    ;;
  up | dhcp4-change | dhcp6-change)
    # Follow the uplink while the VPN is up (Wi-Fi roam, new DHCP gateway).
    if ip -4 rule show pref "$pref" | grep -q "lookup $table"; then
      case "$1" in
        lo | wg0 | tun*) ;;
        *) sync_routes ;;
      esac
    fi
    ;;
esac
exit 0
