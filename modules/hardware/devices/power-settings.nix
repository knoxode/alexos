{
  flake.modules.nixos.common = {
    config,
    lib,
    ...
  }: let
    isDesktop = config.alexos.host.formFactor == "desktop";
    isLaptop = !isDesktop;
  in {
    options.alexos.host.formFactor = lib.mkOption {
      type = lib.types.enum ["desktop" "laptop"];
      default = "laptop";
      description = "Host form factor; drives power and peripheral defaults.";
    };
    config = {
      # Only force governor on desktop
      powerManagement.cpuFreqGovernor = lib.mkIf isDesktop "schedutil";
      services.power-profiles-daemon.enable = isLaptop;
    };
  };
}
