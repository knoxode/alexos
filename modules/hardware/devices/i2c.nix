{
  flake.modules.nixos.common = {
    hardware.i2c = {
      enable = true;
    };
  };
}
