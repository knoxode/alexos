{
  flake.modules.nixos."network" = {
    lib,
    pkgs,
    ...
  }: let
    profileName = "Oxford VPN";

    # Must match networking.wireguard.interfaces.wg0.fwMark (wireguard.nix).
    wgFwMark = "51820";

    dispatcher = pkgs.writeShellApplication {
      name = "oxford-vpn-dispatcher";
      runtimeInputs = with pkgs; [coreutils gnugrep iproute2];
      runtimeEnv.WG_FW_MARK = wgFwMark;
      text = builtins.readFile ./oxford-vpn.sh;
    };

    toggle = pkgs.writeShellApplication {
      name = "oxford-vpn-toggle";
      runtimeInputs = [pkgs.networkmanager pkgs.libnotify];
      text = ''
        if nmcli -t -f NAME connection show --active | grep -qx '${profileName}'; then
          nmcli connection down id '${profileName}'
          notify-send 'Oxford VPN' 'Disconnected'
        else
          notify-send 'Oxford VPN' 'Connecting: finish the University login in the window that opens'
          nmcli connection up id '${profileName}'
        fi
      '';
    };
  in {
    networking.networkmanager = {
      plugins = [pkgs.networkmanager-openconnect];

      ensureProfiles.profiles.oxford-vpn = {
        connection = {
          id = profileName;
          type = "vpn";
          # Never on its own: the login needs a person at a browser, and the
          # session lasts days, not forever.
          autoconnect = false;
        };

        vpn = {
          service-type = "org.freedesktop.NetworkManager.openconnect";
          # The SSO (SAML) login only exists on the /cisco-browser group URL.
          # Bare vpn.ox.ac.uk answers openconnect's XML POST with 404 and falls
          # back to a username/password form (seen on reuby, OXF-205).
          gateway = "vpn.ox.ac.uk/cisco-browser";
          protocol = "anyconnect";
          # SSO/SAML (and MFA) happen in the plugin's browser step each
          # session; nothing is stored.
          authtype = "password";
          # Ask for everything every time; keep nothing in the profile.
          cookie-flags = "2";
          gateway-flags = "2";
          gwcert-flags = "2";
        };

        # IPv6 stays on the existing wg0 path (wireguard.nix routes ::/0 there);
        # leave it alone rather than fight its policy rules.
        ipv4.method = "auto";
        ipv6.method = "ignore";
      };
    };

    environment.etc."NetworkManager/dispatcher.d/40-oxford-vpn" = {
      source = lib.getExe dispatcher;
      mode = "0555";
    };

    environment.systemPackages = [
      toggle
      (pkgs.makeDesktopItem {
        name = "oxford-vpn-toggle";
        desktopName = "Oxford VPN (toggle)";
        comment = "Connect or disconnect the University VPN";
        exec = lib.getExe toggle;
        icon = "network-vpn";
        categories = ["Network"];
      })
    ];
  };
}
