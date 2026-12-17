# Oxford University VPN

A NetworkManager VPN profile, **Oxford VPN**, on every host (`reuby`, `node`,
`nomad`): Cisco AnyConnect protocol to `vpn.ox.ac.uk/cisco-browser` through the
`networkmanager-openconnect` plugin. Defined in
`modules/core/networkProfiles/oxford-vpn.nix`. Not autoconnect; eduroam is
untouched.

The `/cisco-browser` path is what selects Oxford's SSO login. Bare
`vpn.ox.ac.uk` gives a 404 on openconnect's first request and then a plain
username/password form that cannot do SSO.

## Connect / disconnect

- Launcher (`Super+R`): **Oxford VPN (toggle)** connects or disconnects and
  sends a notification.
- Noctalia: the Network tab of the control center lists the profile; the bar
  network widget shows a shield while it is up (`vpn_status`).
- Terminal: `nmcli connection up id "Oxford VPN"` / `nmcli connection down id "Oxford VPN"`.

Connecting opens the plugin's login window (Oxford SSO, then MFA). No password
is stored; every session logs in again. The session lasts about 14 days
(measured in OXF-204), after which the profile drops and the next connect asks
for SSO again. A FIDO2/USB key may not work inside the plugin's embedded
browser; use the authenticator app for MFA.

## What it routes

`ipv4.method = auto`: whatever the gateway pushes (split or full tunnel).
IPv6 is ignored on the tunnel; IPv6 keeps going over `wg0` as before.

While it is up, `40-oxford-vpn` (NetworkManager dispatcher) copies the physical
default route into table 51822 and sends WireGuard's marked packets
(fwmark 51820) there, so `wg0` and its endpoint keep using the real uplink.
Routes to the homelab, LAN and WireGuard peers on `wg0` are more specific than
any default route and win. So `node`'s ARC relay path over WireGuard keeps
working. On disconnect the rule and table are removed.

DNS: systemd-resolved takes the VPN's servers and domains per link while it is
up, and drops them on disconnect.

## Checks after connecting

```sh
ip route show default; ip rule show | grep 51820
resolvectl status | head -40
wg show wg0 latest-handshakes      # recent handshake
ping -c2 10.8.0.2                  # homelab gateway
resolvectl query www.ox.ac.uk
```

## Terms

The University's VPN terms and any limits on this use are the owner's to check
with IT Services; nothing here decides it.
