{
  flake.modules.nixos."gpu-nvidia" = {
    config,
    lib,
    ...
  }: {
    services.xserver.videoDrivers = ["nvidia"];

    hardware.nvidia = {
      # mkDefault: a host can pin a different driver branch.
      package = lib.mkDefault config.boot.kernelPackages.nvidiaPackages.production;
      modesetting.enable = true;

      powerManagement.enable = true;

      # mkDefault: hosts with a pre-Turing GPU, which the open modules do not
      # support, set this to false.
      open = lib.mkDefault true;
    };
  };
}
