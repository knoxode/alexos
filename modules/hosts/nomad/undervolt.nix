# Less voltage at the same speed, for the CPU cores and their cache.
#
# Tested 2026-12-28 on the charger only, with stress-ng --verify: -100 mV passed 25
# minutes, but -115 mV gave a wrong result without a crash or a kernel error. So
# the margin is thin. Signs that it is too strong: freezes, programs that crash at
# random, failed checksums, builds that fail once and then work. If so, use -75.
#
# A BIOS update may lock this.
{
  flake.modules.nixos.host-nomad = {
    config,
    lib,
    ...
  }: let
    cfg = config.services.undervolt;
    systemctl = "${config.systemd.package}/bin/systemctl";
    reapply = "${systemctl} restart --no-block undervolt-reapply.service";
  in {
    services.undervolt = {
      enable = true;
      # Covers the cache too.
      coreOffset = -100;
    };
    # Kernel lockdown refuses the register writes there.
    specialisation.eac-gaming.configuration.services.undervolt.enable = lib.mkForce false;

    # About a second after the charger changes, the firmware replaces the core offset:
    # 0 on battery, about -100 mV on the charger. Write ours again after that, and once
    # more in case the firmware was late. undervolt fails if the value does not hold.
    systemd.services.undervolt-reapply = lib.mkIf cfg.enable {
      description = "Undervolt again after the firmware changed it";
      # A quick unplug and replug restarts the wait.
      startLimitIntervalSec = 0;
      serviceConfig.Type = "oneshot";
      script = ''
        for wait in 2 5; do
          sleep "$wait"
          ${config.systemd.services.undervolt.serviceConfig.ExecStart}
        done
      '';
    };

    services.udev.extraRules = lib.mkIf cfg.enable ''
      ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", RUN+="${reapply}"
    '';

    # The charger can also change during sleep.
    powerManagement.resumeCommands = lib.mkIf cfg.enable reapply;
  };
}
