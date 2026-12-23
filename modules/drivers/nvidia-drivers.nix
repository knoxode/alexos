{
  flake.modules.nixos."nvidia-drivers" = {
    lib,
    config,
    ...
  }:
    with lib;
    let
      cfg = config.drivers.nvidia;
    in {
      options.drivers.nvidia = {
        enable = mkEnableOption "Enable Nvidia Drivers";
      };

      config = mkIf cfg.enable {
        services.xserver.videoDrivers = ["nvidia"];

        hardware.nvidia = {
          # mkDefault: a host can pin a different driver branch.
          package = mkDefault config.boot.kernelPackages.nvidiaPackages.production;
          modesetting.enable = true;

          powerManagement.enable = true;

          # mkDefault: hosts with a pre-Turing GPU, which the open modules do not
          # support, set this to false.
          open = mkDefault true;
        };
      };
    };
}
