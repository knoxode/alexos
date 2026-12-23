{
  flake.modules.nixos."network" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    wifiPowersave = pkgs.writeShellApplication {
      name = "wifi-powersave";
      runtimeInputs = [pkgs.iw];
      text = builtins.readFile ./wifi-powersave.sh;
    };

    wifiPowersaveDispatcher = pkgs.writeShellApplication {
      name = "wifi-powersave-dispatcher";
      runtimeInputs = [config.systemd.package];
      text = ''
        case "$2" in
          up|reapply|connectivity-change)
            systemctl start --no-block wifi-powersave.service
            ;;
        esac
      '';
    };
  in {
    options.alexos.host = {
      wifiPowersave = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow Wi-Fi powersave on battery; AC power disables it. False keeps it off everywhere.";
      };
    };

    config = {
      systemd.network.wait-online.enable = false;

      # Local DNS cache on 127.0.0.53; NM switches its dns mode automatically.
      services.resolved.enable = true;

      networking = {
        networkmanager = {
          enable = true;
          # The NixOS `wifi.powersave` bool maps true to 3 (disable) and false to
          # 2 (enable), which is inverted. Set the NM value directly: 1 = ignore
          # so the AC/battery dispatcher owns it; 3 = disable everywhere.
          connectionConfig."wifi.powersave" = lib.mkForce (
            if config.alexos.host.wifiPowersave
            then 1
            else 3
          );
        };
        # No WWAN modem on any fleet host; NM's default enable only ships the
        # ModemManager stack and an inactive service.
        modemmanager.enable = false;

        firewall = {
          enable = true;

          # Only what actually listens: sshd and the wg0 listen port. WireGuard
          # peers are reached via the i6 gateway's endpoint port (51821), which
          # is outbound-only; return traffic lands on 1235.
          allowedTCPPorts = [22];
          allowedUDPPorts = [1235];
        };
      };

      # NetworkManager re-applies wifi.powersave on every association, so a
      # dispatcher re-runs the policy after `up`; udev re-runs it when the AC
      # adapter changes. Desktops have no Mains supply and stay on AC.
      systemd.services.wifi-powersave = lib.mkIf config.alexos.host.wifiPowersave {
        description = "Apply Wi-Fi powersave from AC/battery state";
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe wifiPowersave;
        };
      };

      services.udev.extraRules = lib.mkIf config.alexos.host.wifiPowersave ''
        SUBSYSTEM=="power_supply", ATTR{online}=="0", TAG+="systemd", ENV{SYSTEMD_WANTS}="wifi-powersave.service"
        SUBSYSTEM=="power_supply", ATTR{online}=="1", TAG+="systemd", ENV{SYSTEMD_WANTS}="wifi-powersave.service"
      '';

      environment.etc = lib.mkIf config.alexos.host.wifiPowersave {
        "NetworkManager/dispatcher.d/30-wifi-powersave" = {
          source = lib.getExe wifiPowersaveDispatcher;
          mode = "0555";
        };
      };

      environment.systemPackages = with pkgs; [
        networkmanagerapplet
      ];
    };
  };
}
