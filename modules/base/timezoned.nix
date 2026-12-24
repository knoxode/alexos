{
  flake.modules.nixos.common = {
    services.automatic-timezoned.enable = true;
  };
}
